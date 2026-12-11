<?php

declare(strict_types=1);

namespace Cronos\Api;

use InvalidArgumentException;

const THIRD_PARTY_BRAND = '/track[\s_-]*concursos|premium[\s_-]+track/iu';

/** JSON de assinatura compatível com _canonicalJson no cliente Flutter. */
function canonical_json(mixed $value): string
{
    if (is_array($value)) {
        if (array_is_list($value)) {
            return '[' . implode(',', array_map(canonical_json(...), $value)) . ']';
        }
        ksort($value, SORT_STRING);
        $pairs = [];
        foreach ($value as $key => $item) {
            $pairs[] = json_encode((string) $key, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR)
                . ':' . canonical_json($item);
        }
        return '{' . implode(',', $pairs) . '}';
    }
    return json_encode($value, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
}

/**
 * Limpa os metadados vindos do snapshot (#48): marca de terceiro, linhas
 * decorativas, rótulos de ficha e título ou órgão vazios.
 *
 * @param array<string,mixed> $record
 * @return array<string,mixed>
 */
function clean_metadata(array $record): array
{
    foreach (['titulo', 'orgao', 'banca', 'cargo', 'descricao'] as $field) {
        $value = trim((string) ($record[$field] ?? ''));
        if (str_contains($value, '====') || stripos($value, 'FICHA INFORMATIVA') !== false) {
            $value = '';
        }
        $record[$field] = $value;
    }
    // O órgão que falta vem da descrição no formato "ÓRGÃO - EDITAL ...".
    if ($record['orgao'] === '' && preg_match('/^(.+?)\s+-\s+EDITAL\b/iu', $record['descricao'], $match)) {
        $record['orgao'] = trim($match[1]);
    }
    if ($record['titulo'] === '') {
        $record['titulo'] = $record['orgao'];
    }
    if (preg_match(THIRD_PARTY_BRAND, $record['descricao'])) {
        $record['descricao'] = implode(' - ', array_filter([$record['titulo'], $record['cargo']]));
    }
    if (isset($record['tags']) && is_array($record['tags'])) {
        $record['tags'] = array_values(array_filter($record['tags'],
            static fn ($tag): bool => is_string($tag) && !preg_match(THIRD_PARTY_BRAND, $tag)));
    }
    foreach (['titulo', 'orgao', 'banca', 'cargo', 'descricao'] as $field) {
        if (preg_match(THIRD_PARTY_BRAND, $record[$field])) {
            throw new InvalidArgumentException("Marca de terceiro em $field do edital {$record['id']}.");
        }
    }
    if ($record['titulo'] === '' || $record['orgao'] === '') {
        throw new InvalidArgumentException("Edital {$record['id']} sem título ou órgão.");
    }
    return $record;
}

/** Extensões aceitas por tipo de material (#37); iguais às do validador do app. */
const MATERIAL_TYPES = ['mapa_mental' => ['pdf', 'png', 'jpg', 'jpeg'], 'audio' => ['mp3', 'm4a', 'ogg']];

/** @return array{0: string, 1: array<int,array<string,mixed>>} arquivo do edital e materiais */
function reviewed_entry(mixed $entry): array
{
    if (is_string($entry)) {
        return [$entry, []];
    }
    if (!is_array($entry) || !is_string($entry['arquivo'] ?? null) || !is_array($entry['materiais'] ?? [])
        || count($entry['materiais'] ?? []) > 50) {
        throw new InvalidArgumentException('Revisão de edital inválida.');
    }
    return [$entry['arquivo'], array_values($entry['materiais'] ?? [])];
}

/** @return array<string,mixed> item publicado e o caminho local em "origem" */
function describe_material(mixed $material): array
{
    $path = is_array($material) ? ($material['caminho'] ?? null) : null;
    $title = is_array($material) ? trim((string) ($material['titulo'] ?? '')) : '';
    $type = is_array($material) ? (string) ($material['tipo'] ?? '') : '';
    $extension = is_string($path) ? strtolower(pathinfo($path, PATHINFO_EXTENSION)) : '';
    if ($title === '' || preg_match(THIRD_PARTY_BRAND, $title) || !in_array($extension, MATERIAL_TYPES[$type] ?? [], true)
        || !is_file($path) || is_link($path) || filesize($path) < 1 || filesize($path) > 100 * 1024 * 1024) {
        throw new InvalidArgumentException('Material de apoio ausente ou inválido.');
    }
    $hash = hash_file('sha256', $path);
    return ['tipo' => $type, 'titulo' => $title, 'arquivo' => "arquivos/$hash.$extension",
        'sha256' => $hash, 'tamanhoBytes' => filesize($path), 'origem' => $path];
}

function stage_signed_catalog(array $records, array $reviewedFiles, string $privateKey, string $outputDir): array
{
    $catalog = build_signed_catalog($records, $reviewedFiles, $privateKey);
    if (file_exists($outputDir) || !mkdir($outputDir, 0700) || !mkdir($outputDir . '/arquivos', 0700)) {
        throw new InvalidArgumentException('Diretório de staging deve ser novo.');
    }
    foreach ($catalog['payload']['editais'] as $item) {
        if ($item['estado'] !== 'disponivel') {
            continue;
        }
        [$source, $materials] = reviewed_entry($reviewedFiles[$item['id']]);
        stage_file($source, $item, $outputDir);
        foreach ($materials as $index => $material) {
            stage_file($material['caminho'], $item['materiais'][$index], $outputDir);
        }
    }
    $json = json_encode($catalog, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR);
    if (file_put_contents($outputDir . '/catalog.json', $json, LOCK_EX) !== strlen($json)) {
        throw new InvalidArgumentException('Falha ao preparar manifesto.');
    }
    return $catalog;
}

/** Copia um arquivo para o staging com o nome do hash, sem sobrescrever conteúdo diferente. */
function stage_file(string $source, array $published, string $outputDir): void
{
    $bytes = file_get_contents($source);
    if ($bytes === false || strlen($bytes) !== $published['tamanhoBytes'] ||
        hash('sha256', $bytes) !== $published['sha256']) {
        throw new InvalidArgumentException('Arquivo revisado alterado durante staging.');
    }
    $target = $outputDir . '/' . $published['arquivo'];
    // O mesmo material pode servir a vários editais.
    if (!is_file($target)) {
        $stream = fopen($target, 'x');
        if ($stream === false || fwrite($stream, $bytes) !== strlen($bytes)) {
            throw new InvalidArgumentException('Falha ao preparar arquivo imutável.');
        }
        fclose($stream);
    }
    if (hash_file('sha256', $target) !== $published['sha256']) {
        throw new InvalidArgumentException('Arquivo preparado não confere.');
    }
}

/** @param array<int,array<string,mixed>> $records @param array<string,string|array<string,mixed>> $reviewedFiles */
function build_signed_catalog(array $records, array $reviewedFiles, string $privateKey): array
{
    if (count($records) < 1 || count($records) > 500 || strlen($privateKey) !== SODIUM_CRYPTO_SIGN_SECRETKEYBYTES) {
        throw new InvalidArgumentException('Catálogo ou chave inválidos.');
    }
    $ids = [];
    $items = [];
    foreach ($records as $record) {
        $id = $record['id'] ?? null;
        if (!is_string($id) || trim($id) === '' || isset($ids[$id])) {
            throw new InvalidArgumentException('ID de edital ausente ou duplicado.');
        }
        $ids[$id] = true;
        $record = clean_metadata($record);
        $imagem = $record['imagem'] ?? null;
        unset($record['arquivo'], $record['arquivoNome'], $record['imagem'],
            $record['sha256'], $record['tamanhoBytes'], $record['estado'], $record['materiais']);
        // Logo da instituição (opcional, só exibição): precisa já vir como
        // caminho endereçado por conteúdo (imagens/<sha256>.ext), preparado
        // fora deste script. Não participa da verificação de integridade do
        // edital em si (issue #28 - ícone do órgão).
        if (is_string($imagem) && preg_match('~^imagens/[a-f0-9]{64}\.(?:png|jpg|jpeg)$~D', $imagem)) {
            $record['imagem'] = $imagem;
        }
        $record['estado'] = 'pendente';
        if (isset($reviewedFiles[$id])) {
            [$path, $materials] = reviewed_entry($reviewedFiles[$id]);
            if (!is_file($path) || is_link($path) || filesize($path) < 1 || filesize($path) > 100 * 1024 * 1024) {
                throw new InvalidArgumentException('Arquivo revisado ausente ou inválido.');
            }
            $bytes = file_get_contents($path);
            if ($bytes === false || !is_array(json_decode($bytes, true, 32, JSON_THROW_ON_ERROR))) {
                throw new InvalidArgumentException('Arquivo revisado não é JSON válido.');
            }
            $hash = hash('sha256', $bytes);
            $record['estado'] = 'disponivel';
            $record['arquivo'] = 'arquivos/' . $hash . '.json';
            $record['sha256'] = $hash;
            $record['tamanhoBytes'] = strlen($bytes);
            foreach ($materials as $material) {
                $published = describe_material($material);
                unset($published['origem']);
                $record['materiais'][] = $published;
            }
        }
        $items[] = $record;
    }
    foreach ($reviewedFiles as $id => $_) {
        if (!isset($ids[$id])) {
            throw new InvalidArgumentException('Arquivo sem ID no catálogo.');
        }
    }
    $payload = ['version' => 1, 'editais' => $items];
    $message = canonical_json($payload);
    $signature = sodium_crypto_sign_detached($message, $privateKey);
    $public = sodium_crypto_sign_publickey_from_secretkey($privateKey);
    if (!sodium_crypto_sign_verify_detached($signature, $message, $public)) {
        throw new InvalidArgumentException('Falha ao verificar assinatura gerada.');
    }
    $envelope = ['version' => 1, 'payload' => $payload,
        'signature' => rtrim(strtr(base64_encode($signature), '+/', '-_'), '=')];
    if (strlen(json_encode($envelope, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR)) > 2 * 1024 * 1024) {
        throw new InvalidArgumentException('Catálogo excede o limite de tamanho.');
    }
    return $envelope;
}
