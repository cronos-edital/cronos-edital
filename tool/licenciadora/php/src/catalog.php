<?php

declare(strict_types=1);

namespace Cronos\Api;

use InvalidArgumentException;
use PDO;
use RuntimeException;

const CATALOG_ORIGIN = 'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/';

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

/** Fetch only from the fixed HTTPS origin, with no redirects or alternate hosts. */
function catalog_fetch(string $path): string
{
    $safe = catalog_path($path);
    $url = CATALOG_ORIGIN . implode('/', array_map('rawurlencode', explode('/', $safe)));
    $body = '';
    $handle = curl_init($url);
    curl_setopt_array($handle, [
        CURLOPT_FOLLOWLOCATION => false,
        CURLOPT_CONNECTTIMEOUT => 5,
        CURLOPT_TIMEOUT => 15,
        CURLOPT_SSL_VERIFYPEER => true,
        CURLOPT_SSL_VERIFYHOST => 2,
        CURLOPT_WRITEFUNCTION => static function ($handle, string $chunk) use (&$body): int {
            if (strlen($body) + strlen($chunk) > 4 * 1024 * 1024) {
                return 0;
            }
            $body .= $chunk;
            return strlen($chunk);
        },
    ]);
    try {
        if (curl_exec($handle) === false || curl_getinfo($handle, CURLINFO_HTTP_CODE) !== 200) {
            throw new RuntimeException('Origem do catálogo indisponível.');
        }
        return $body;
    } finally {
        curl_close($handle);
    }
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
    if (!is_array($decoded)) {
        throw new InvalidArgumentException('Catálogo premium inválido.');
    }
    catalog_payload($decoded);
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
    foreach (catalog_payload($catalog ?? catalog_source())['editais'] as $entry) {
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
            'imagem' => $image === '' ? '' : '/' . $image];
        $ids[$id] = true;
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
