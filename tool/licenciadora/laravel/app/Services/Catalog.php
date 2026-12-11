<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use RuntimeException;

/**
 * Lê exclusivamente o catálogo assinado publicado localmente (o manifesto é
 * gerado e assinado fora da HostGator; aqui só se verifica e serve). Nunca
 * mais busca em origem remota (issue #41).
 */
class Catalog
{
    public static function safePath(string $raw): string
    {
        $path = rawurldecode(trim($raw));
        if ($path === 'catalog.json') {
            return $path;
        }
        if (preg_match('~^arquivos/[a-f0-9]{64}\.json$~D', $path)
            || preg_match('~^imagens/[a-f0-9]{64}\.(?:png|jpg|jpeg)$~D', $path)) {
            return $path;
        }
        throw new InvalidArgumentException('Caminho de edital premium inválido.');
    }

    private static function canonicalJson(mixed $value): string
    {
        if (is_array($value)) {
            if (array_is_list($value)) {
                return '['.implode(',', array_map(self::canonicalJson(...), $value)).']';
            }
            ksort($value, SORT_STRING);
            $pairs = [];
            foreach ($value as $key => $item) {
                $pairs[] = json_encode((string) $key, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR)
                    .':'.self::canonicalJson($item);
            }
            return '{'.implode(',', $pairs).'}';
        }
        return json_encode($value, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    }

    private function catalogDir(): string
    {
        $dir = config('cronos.catalog_dir');
        if (! is_string($dir) || $dir === '' || ! is_dir($dir)) {
            throw new RuntimeException('Diretório do catálogo assinado não configurado.');
        }
        return rtrim((string) realpath($dir), '/');
    }

    /** Envelope validado: version, payload (version, editais[]) e assinatura Ed25519. */
    public function source(): array
    {
        $decoded = json_decode($this->fetchRaw('catalog.json'), true, 32, JSON_THROW_ON_ERROR);
        if (! is_array($decoded) || ($decoded['version'] ?? null) !== 1
            || ! is_array($decoded['payload'] ?? null) || ($decoded['payload']['version'] ?? null) !== 1
            || ! is_string($decoded['signature'] ?? null)) {
            throw new InvalidArgumentException('Envelope do catálogo premium inválido.');
        }
        $payload = $decoded['payload'];
        $entries = $payload['editais'] ?? null;
        if (! is_array($entries) || count($entries) < 1 || count($entries) > 500) {
            throw new InvalidArgumentException('Catálogo premium com quantidade inválida.');
        }
        $ids = [];
        foreach ($entries as $item) {
            if (! is_array($item) || ! is_string($item['id'] ?? null) || trim($item['id']) === ''
                || isset($ids[$item['id']])) {
                throw new InvalidArgumentException('ID de edital premium inválido ou duplicado.');
            }
            $ids[$item['id']] = true;
            if (isset($item['imagem']) && (! is_string($item['imagem'])
                || ! preg_match('~^imagens/[a-f0-9]{64}\.(?:png|jpg|jpeg)$~D', $item['imagem']))) {
                throw new InvalidArgumentException('Imagem de edital premium fora do schema.');
            }
            if (($item['estado'] ?? null) === 'pendente') {
                if (array_intersect(['arquivo', 'sha256', 'tamanhoBytes'], array_keys($item))) {
                    throw new InvalidArgumentException('Edital pendente não pode ter arquivo.');
                }
            } elseif (($item['estado'] ?? null) !== 'disponivel'
                || ! is_string($item['arquivo'] ?? null)
                || ! preg_match('~^arquivos/[a-f0-9]{64}\.json$~D', $item['arquivo'])
                || ! is_string($item['sha256'] ?? null)
                || ! preg_match('/^[a-f0-9]{64}$/D', $item['sha256'])
                || ! is_int($item['tamanhoBytes'] ?? null) || $item['tamanhoBytes'] < 1
                || $item['tamanhoBytes'] > 100 * 1024 * 1024
                || $item['arquivo'] !== 'arquivos/'.$item['sha256'].'.json') {
                throw new InvalidArgumentException('Edital premium disponível fora do schema.');
            }
        }
        $publicKey = base64_decode((string) config('cronos.catalog_public_key'), true);
        $signature = base64_decode(strtr($decoded['signature'], '-_', '+/'), true);
        if ($publicKey === false || strlen($publicKey) !== SODIUM_CRYPTO_SIGN_PUBLICKEYBYTES
            || $signature === false || strlen($signature) !== SODIUM_CRYPTO_SIGN_BYTES) {
            throw new InvalidArgumentException('Chave pública ou assinatura do catálogo inválida.');
        }
        if (! sodium_crypto_sign_verify_detached($signature, self::canonicalJson($payload), $publicKey)) {
            throw new InvalidArgumentException('Assinatura do catálogo premium inválida.');
        }
        return $decoded;
    }

    /** Lê o manifesto ou um arquivo de edital/logo já publicado, só do diretório local. */
    public function fetch(string $path): string
    {
        $safe = self::safePath($path);
        if ($safe === 'catalog.json' || str_starts_with($safe, 'imagens/')) {
            // Logos não participam da assinatura (só exibição); safePath já
            // restringe à forma imagens/<sha256>.(png|jpg|jpeg).
            return $this->fetchRaw($safe);
        }
        $data = $this->fetchRaw($safe);
        $source = $this->source();
        $matched = false;
        foreach ($source['payload']['editais'] as $entry) {
            if (($entry['estado'] ?? '') === 'disponivel' && ($entry['arquivo'] ?? '') === $safe
                && ($entry['sha256'] ?? '') === hash('sha256', $data)
                && ($entry['tamanhoBytes'] ?? null) === strlen($data)) {
                $matched = true;
                break;
            }
        }
        if (! $matched) {
            throw new RuntimeException('Arquivo premium não corresponde ao manifesto assinado.');
        }
        return $data;
    }

    private function fetchRaw(string $safe): string
    {
        $base = $this->catalogDir();
        $file = realpath($base.'/'.$safe);
        if ($file === false || ! str_starts_with($file, $base.DIRECTORY_SEPARATOR) || ! is_file($file)) {
            throw new RuntimeException('Arquivo do catálogo premium indisponível.');
        }
        $size = filesize($file);
        if ($size === false || $size < 1 || $size > ($safe === 'catalog.json' ? 2 * 1024 * 1024 : 100 * 1024 * 1024)) {
            throw new RuntimeException('Tamanho de arquivo do catálogo inválido.');
        }
        $data = file_get_contents($file);
        if ($data === false || strlen($data) !== $size) {
            throw new RuntimeException('Falha ao ler arquivo do catálogo premium.');
        }
        return $data;
    }

    private static function clean(mixed $value): string
    {
        $text = trim((string) ($value ?? ''));
        return str_contains($text, 'FICHA INFORMATIVA') || str_contains($text, '====')
            || mb_strtolower($text) === 'a definir' ? '' : $text;
    }

    /** Lista para exibição: inclui pendentes (sem arquivo) e disponíveis. */
    public function list(): array
    {
        $catalog = $this->source();
        $items = [];
        $ids = [];
        foreach ($catalog['payload']['editais'] as $entry) {
            $id = $entry['id'];
            $image = trim((string) ($entry['imagem'] ?? ''));
            $items[] = [
                'id' => $id,
                'titulo' => self::clean($entry['titulo'] ?? null) ?: $id,
                'cargo' => self::clean($entry['cargo'] ?? null),
                'orgao' => self::clean($entry['orgao'] ?? null),
                'banca' => self::clean($entry['banca'] ?? null),
                'ano' => trim((string) ($entry['ano'] ?? '')),
                'imagem' => $image === '' ? '' : '/'.$image,
                'estado' => $entry['estado'],
                'catalogoAssinado' => true,
            ];
            $ids[$id] = true;
        }
        foreach (DB::table('editais')->where('premium', true)->orderBy('titulo')
            ->get(['id', 'titulo', 'cargo', 'orgao', 'banca', 'ano', 'imagem', 'salario', 'materias']) as $row) {
            if (isset($ids[$row->id])) {
                continue;
            }
            $item = (array) $row;
            $item['imagem'] = $item['imagem'] === '' ? '' : '/'.$item['imagem'];
            $item['estado'] = 'legado';
            $item['catalogoAssinado'] = false;
            $items[] = $item;
        }
        return $items;
    }
}
