<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use InvalidArgumentException;
use RuntimeException;

class Catalog
{
    private const ORIGIN = 'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/';

    public static function safePath(string $raw): string
    {
        $path = rawurldecode(trim($raw));
        if ($path === '' || str_starts_with($path, '/') || str_contains($path, '\\')
            || str_contains($path, '%') || preg_match('/[?#\x00-\x1f]/', $path)
            || preg_match('/^[a-z][a-z0-9+.-]*:/i', $path)
            || count(array_intersect(explode('/', $path), ['', '.', '..'])) > 0) {
            throw new InvalidArgumentException('Caminho de edital premium inválido.');
        }
        $extension = strtolower(strrchr(basename($path), '.') ?: '');
        if (! in_array($extension, ['.json','.png','.jpg','.jpeg'], true)) {
            throw new InvalidArgumentException('Extensão de edital premium não permitida.');
        }
        return $path;
    }

    public function fetch(string $path): string
    {
        $safe = self::safePath($path);
        $url = self::ORIGIN.implode('/', array_map('rawurlencode', explode('/', $safe)));
        $response = Http::timeout(15)->connectTimeout(5)->withoutRedirecting()->get($url);
        if (! $response->ok() || strlen($response->body()) > 4 * 1024 * 1024) {
            throw new RuntimeException('Origem do catálogo indisponível.');
        }
        return $response->body();
    }

    private static function clean(mixed $value): string
    {
        $text = trim((string) ($value ?? ''));
        return str_contains($text, 'FICHA INFORMATIVA') || str_contains($text, '====')
            || mb_strtolower($text) === 'a definir' ? '' : $text;
    }

    public function list(): array
    {
        $catalog = json_decode($this->fetch('catalog.json'), true, 32, JSON_THROW_ON_ERROR);
        if (! is_array($catalog)) throw new InvalidArgumentException('Catálogo premium inválido.');
        $payload = isset($catalog['payload']) && is_array($catalog['payload']) ? $catalog['payload'] : $catalog;
        $entries = $payload['editais'] ?? null;
        if (! is_array($entries) || count($entries) < 1 || count($entries) > 500) {
            throw new InvalidArgumentException('Catálogo premium inválido.');
        }
        $items = []; $ids = [];
        foreach ($entries as $entry) {
            if (! is_array($entry)) continue;
            $id = trim((string) ($entry['id'] ?? ''));
            if ($id === '') continue;
            $description = trim((string) ($entry['descricao'] ?? ''));
            $file = rawurldecode(trim((string) ($entry['arquivo'] ?? '')));
            $folder = str_contains($file, '/') ? trim(basename(dirname($file))) : '';
            $agency = self::clean($entry['orgao'] ?? null);
            if ($agency === '' && preg_match('/^(.*?)\s+-\s+EDITAL/i', $description, $match)) $agency = trim($match[1]);
            $title = self::clean($entry['titulo'] ?? null);
            if ($title === '') $title = $folder !== '' ? $folder : ($agency !== '' ? $agency : $id);
            $year = trim((string) ($entry['ano'] ?? ''));
            if (preg_match('/\s+-\s+EDITAL.*?\b((?:19|20)\d{2})\b/i', $description, $match)) $year = $match[1];
            $image = trim((string) ($entry['imagem'] ?? ''));
            $items[] = ['id'=>$id, 'titulo'=>$title, 'cargo'=>self::clean($entry['cargo'] ?? null),
                'orgao'=>$agency,'banca'=>self::clean($entry['banca'] ?? null),'ano'=>$year,
                'imagem'=>$image === '' ? '' : '/'.$image];
            $ids[$id] = true;
        }
        foreach (DB::table('editais')->where('premium', true)->orderBy('titulo')
            ->get(['id','titulo','cargo','orgao','banca','ano','imagem','salario','materias']) as $row) {
            if (isset($ids[$row->id])) continue;
            $item = (array) $row;
            $item['imagem'] = $item['imagem'] === '' ? '' : '/'.$item['imagem'];
            $items[] = $item;
        }
        return $items;
    }
}
