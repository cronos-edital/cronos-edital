<?php

declare(strict_types=1);

namespace Cronos\Api;

use InvalidArgumentException;
use PDO;
use RuntimeException;

const CATALOG_BASE_URL = 'https://api.tapiocageek.com.br/';

function catalog_path(string $raw): string
{
    $path = rawurldecode(trim($raw));
    if ($path === '' || str_starts_with($path, '/') || str_contains($path, '\\') ||
        str_contains($path, '%') || preg_match('/[?#\x00-\x1f]/', $path) ||
        preg_match('/^[a-z][a-z0-9+.-]*:/i', $path)) {
        throw new InvalidArgumentException('Caminho de edital premium inválido.');
    }
    $parts = explode('/', $path);
    if (array_intersect($parts, ['', '.', '..'])) {
        throw new InvalidArgumentException('Caminho de edital premium inválido.');
    }
    $ext = strtolower(strrchr(end($parts), '.') ?: '');
    if (!in_array($ext, ['.json', '.png', '.jpg', '.jpeg'], true)) {
        throw new InvalidArgumentException('Extensão de edital premium não permitida.');
    }
    return $path;
}

/** Read only the locally published manifest and immutable assets. */
function catalog_fetch(string $path): string
{
    $safe = catalog_path($path);
    if ($safe !== 'catalog.json' && !preg_match('~^arquivos/[a-f0-9]{64}\.json$~D', $safe)) {
        throw new InvalidArgumentException('Arquivo fora do catálogo publicado.');
    }
    $root = getenv('CRONOS_CATALOG_DIR');
    if (!is_string($root) || $root === '' || !is_dir($root)) {
        throw new RuntimeException('Diretório do catálogo não configurado.');
    }
    $base = realpath($root);
    $file = realpath($base . '/' . $safe);
    if ($file === false || !str_starts_with($file, $base . DIRECTORY_SEPARATOR) || !is_file($file)) {
        throw new RuntimeException('Arquivo do catálogo indisponível.');
    }
    $size = filesize($file);
    if ($size === false || $size < 1 || $size > ($safe === 'catalog.json' ? 2 * 1024 * 1024 : 100 * 1024 * 1024)) {
        throw new RuntimeException('Tamanho de arquivo inválido.');
    }
    $data = file_get_contents($file);
    if ($data === false || strlen($data) !== $size) {
        throw new RuntimeException('Falha ao ler catálogo local.');
    }
    if ($safe !== 'catalog.json') {
        $published = catalog_payload(catalog_source());
        $matched = false;
        foreach ($published['editais'] as $entry) {
            if (($entry['estado'] ?? '') === 'disponivel' && ($entry['arquivo'] ?? '') === $safe &&
                ($entry['sha256'] ?? '') === hash('sha256', $data) &&
                ($entry['tamanhoBytes'] ?? null) === $size) {
                $matched = true;
                break;
            }
        }
        if (!$matched) {
            throw new RuntimeException('Arquivo não corresponde ao manifesto.');
        }
    }
    return $data;
}

/** @return array<string, mixed> */
function catalog_payload(array $catalog): array
{
    $payload = isset($catalog['payload']) && is_array($catalog['payload'])
        ? $catalog['payload'] : $catalog;
    if (!isset($payload['editais']) || !is_array($payload['editais']) ||
        count($payload['editais']) < 1 || count($payload['editais']) > 500) {
        throw new InvalidArgumentException('Catálogo premium inválido.');
    }
    return $payload;
}

function catalog_source(): array
{
    $decoded = json_decode(catalog_fetch('catalog.json'), true, 32, JSON_THROW_ON_ERROR);
    if (!is_array($decoded) || ($decoded['version'] ?? null) !== 1 ||
        !is_array($decoded['payload'] ?? null) || ($decoded['payload']['version'] ?? null) !== 1 ||
        !is_string($decoded['signature'] ?? null)) {
        throw new InvalidArgumentException('Envelope assinado inválido.');
    }
    $payload = catalog_payload($decoded);
    $ids = [];
    foreach ($payload['editais'] as $item) {
        if (!is_array($item) || !is_string($item['id'] ?? null) ||
            trim($item['id']) === '' || isset($ids[$item['id']])) {
            throw new InvalidArgumentException('ID de edital inválido ou duplicado.');
        }
        $ids[$item['id']] = true;
        if (($item['estado'] ?? null) === 'pendente') {
            if (array_intersect(['arquivo', 'imagem', 'sha256', 'tamanhoBytes'], array_keys($item))) {
                throw new InvalidArgumentException('Item pendente com arquivo.');
            }
        } elseif (($item['estado'] ?? null) !== 'disponivel' ||
            !is_string($item['arquivo'] ?? null) ||
            !preg_match('~^arquivos/[a-f0-9]{64}\.json$~D', $item['arquivo']) ||
            !is_string($item['sha256'] ?? null) ||
            !preg_match('/^[a-f0-9]{64}$/D', $item['sha256']) ||
            !is_int($item['tamanhoBytes'] ?? null) || $item['tamanhoBytes'] < 1 ||
            $item['tamanhoBytes'] > 100 * 1024 * 1024 ||
            $item['arquivo'] !== 'arquivos/' . $item['sha256'] . '.json') {
            throw new InvalidArgumentException('Item disponível inválido.');
        }
    }
    $public = base64_decode((string) getenv('CRONOS_CATALOG_PUBLIC_KEY'), true);
    $signature = base64_decode(strtr($decoded['signature'], '-_', '+/'), true);
    if ($public === false || strlen($public) !== SODIUM_CRYPTO_SIGN_PUBLICKEYBYTES ||
        $signature === false || strlen($signature) !== SODIUM_CRYPTO_SIGN_BYTES) {
        throw new InvalidArgumentException('Chave pública ou assinatura inválida.');
    }
    require_once __DIR__ . '/signed_catalog.php';
    if (!sodium_crypto_sign_verify_detached($signature, canonical_json($payload), $public)) {
        throw new InvalidArgumentException('Assinatura do catálogo inválida.');
    }
    return $decoded;
}

function catalog_clean($value): string
{
    $text = trim((string) ($value ?? ''));
    return str_contains($text, 'FICHA INFORMATIVA') || str_contains($text, '====') ||
        mb_strtolower($text) === 'a definir' ? '' : $text;
}

/** @return array<int, array<string, mixed>> */
function catalog_list(PDO $pdo, ?array $catalog = null): array
{
    $items = [];
    $ids = [];
    $source = $catalog ?? catalog_source();
    foreach (catalog_payload($source)['editais'] as $entry) {
        if (!is_array($entry)) {
            continue;
        }
        $id = trim((string) ($entry['id'] ?? ''));
        if ($id === '') {
            continue;
        }
        $description = trim((string) ($entry['descricao'] ?? ''));
        $file = rawurldecode(trim((string) ($entry['arquivo'] ?? '')));
        $folder = str_contains($file, '/') ? trim(basename(dirname($file))) : '';
        $agency = catalog_clean($entry['orgao'] ?? null);
        if ($agency === '' && preg_match('/^(.*?)\s+-\s+EDITAL/i', $description, $match)) {
            $agency = trim($match[1]);
        }
        $title = catalog_clean($entry['titulo'] ?? null);
        if ($title === '') {
            $title = $folder !== '' ? $folder : ($agency !== '' ? $agency : $id);
        }
        $year = trim((string) ($entry['ano'] ?? ''));
        if (preg_match('/\s+-\s+EDITAL.*?\b((?:19|20)\d{2})\b/i', $description, $match)) {
            $year = $match[1];
        }
        $image = trim((string) ($entry['imagem'] ?? ''));
        $items[] = ['id' => $id, 'titulo' => $title, 'cargo' => catalog_clean($entry['cargo'] ?? null),
            'orgao' => $agency, 'banca' => catalog_clean($entry['banca'] ?? null), 'ano' => $year,
            'imagem' => $image === '' ? '' : '/' . $image,
            'estado' => $entry['estado'] ?? 'legado'];
        $ids[$id] = true;
    }
    if (($source['version'] ?? null) === 1) {
        return $items;
    }
    $rows = $pdo->query('SELECT id,titulo,cargo,orgao,banca,ano,imagem,salario,materias '
        . 'FROM editais WHERE premium = 1 ORDER BY titulo')->fetchAll();
    foreach ($rows as $row) {
        if (isset($ids[$row['id']])) {
            continue;
        }
        $row['imagem'] = $row['imagem'] === '' ? '' : '/' . $row['imagem'];
        $items[] = $row;
    }
    return $items;
}
