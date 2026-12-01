<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/signed_catalog.php';

use function Cronos\Api\build_signed_catalog;

function check(bool $condition, string $message): void
{
    if (!$condition) {
        throw new RuntimeException($message);
    }
}

$secret = sodium_crypto_sign_secretkey(sodium_crypto_sign_keypair());
$items = build_signed_catalog([
    ['id' => 'ficha', 'titulo' => '', 'orgao' => '', 'banca' => str_repeat('=', 40),
        'cargo' => 'FICHA INFORMATIVA - EDITAL PREMIUM TRACK',
        'descricao' => 'POLÍCIA CIVIL (PCMG) - EDITAL 04/2024', 'tags' => ['edital pronto']],
    ['id' => 'propaganda', 'titulo' => 'SETEC', 'orgao' => 'SETEC', 'banca' => 'INDEPAC',
        'cargo' => 'Agente', 'descricao' => 'importe no seu Track Concursos e comece'],
], [], $secret)['payload']['editais'];

check($items[0]['orgao'] === 'POLÍCIA CIVIL (PCMG)', 'Órgão não derivado.');
check($items[0]['titulo'] === 'POLÍCIA CIVIL (PCMG)', 'Título não derivado.');
check($items[0]['banca'] === '' && $items[0]['cargo'] === '', 'Resíduo mantido.');
check($items[1]['descricao'] === 'SETEC - Agente', 'Marca mantida na descrição.');
check(stripos(json_encode($items), 'track') === false, 'Marca presente no catálogo.');

foreach ([
    ['id' => 'vazio', 'descricao' => 'sem padrão'],
    ['id' => 'marca', 'titulo' => 'Track Concursos', 'orgao' => 'X'],
] as $invalid) {
    try {
        build_signed_catalog([$invalid], [], $secret);
        throw new RuntimeException("Registro inválido aceito: {$invalid['id']}");
    } catch (InvalidArgumentException) {
    }
}

// Materiais de apoio (#37): publicados pelo hash, nunca pelo caminho local.
$root = sys_get_temp_dir() . '/cronos-material-' . bin2hex(random_bytes(6));
mkdir($root);
file_put_contents("$root/e.json", '{"id":"com-material"}');
file_put_contents("$root/audio.mp3", 'conteudo de audio');
$record = [['id' => 'com-material', 'titulo' => 'T', 'orgao' => 'O', 'materiais' => [['forjado' => true]]]];
$entry = ['arquivo' => "$root/e.json", 'materiais' => [
    ['tipo' => 'audio', 'titulo' => 'Resumo', 'caminho' => "$root/audio.mp3"],
]];
$envelope = \Cronos\Api\stage_signed_catalog($record, ['com-material' => $entry], $secret, "$root/out");
$material = $envelope['payload']['editais'][0]['materiais'][0];
check($material['arquivo'] === 'arquivos/' . hash('sha256', 'conteudo de audio') . '.mp3', 'Nome do material.');
check($material['tamanhoBytes'] === 17 && is_file("$root/out/{$material['arquivo']}"), 'Material não preparado.');
check(!str_contains(json_encode($envelope), $root), 'Caminho local publicado.');
foreach ([['tipo' => 'video'], ['tipo' => 'mapa_mental'], ['titulo' => ''], ['caminho' => "$root/falta.mp3"]] as $bad) {
    $invalid = $entry;
    $invalid['materiais'][0] = $bad + $invalid['materiais'][0];
    try {
        build_signed_catalog($record, ['com-material' => $invalid], $secret);
        throw new RuntimeException('Material inválido aceito.');
    } catch (InvalidArgumentException) {
    }
}
$without = build_signed_catalog($record, [], $secret)['payload']['editais'][0];
check(!isset($without['materiais']), 'Edital pendente com materiais.');
array_map('unlink', glob("$root/out/arquivos/*"));
rmdir("$root/out/arquivos");
unlink("$root/out/catalog.json");
rmdir("$root/out");
array_map('unlink', glob("$root/*"));
rmdir($root);

echo "Metadados do catálogo: OK\n";
