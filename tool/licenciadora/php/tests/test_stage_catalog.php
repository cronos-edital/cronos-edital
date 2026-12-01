<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/signed_catalog.php';

use function Cronos\Api\stage_signed_catalog;

$root = sys_get_temp_dir() . '/cronos-stage-' . bin2hex(random_bytes(6));
mkdir($root);
$snapshot = [['id'=>'a','titulo'=>'Teste','orgao'=>'Órgão'], ['id'=>'b','titulo'=>'Pendente','orgao'=>'Órgão']];
file_put_contents($root . '/a.json', '{"id":"a"}');
$key = sodium_crypto_sign_secretkey(sodium_crypto_sign_keypair());
try {
    $output = stage_signed_catalog($snapshot, ['a'=>$root . '/a.json'], $key, $root . '/out');
    $items = $output['payload']['editais'];
    $asset = $root . '/out/' . $items[0]['arquivo'];
    if ($items[0]['estado'] !== 'disponivel' || $items[1]['estado'] !== 'pendente' ||
        hash_file('sha256', $asset) !== $items[0]['sha256'] ||
        !is_file($root . '/out/catalog.json')) {
        throw new RuntimeException('Staging não contém manifesto e artefato íntegros.');
    }
    try {
        stage_signed_catalog($snapshot, [], $key, $root . '/out');
        throw new RuntimeException('Staging existente sobrescrito.');
    } catch (InvalidArgumentException $expected) {
    }
    echo "Staging imutável de arquivos e manifesto: OK\n";
} finally {
    if (is_file($root . '/out/catalog.json')) unlink($root . '/out/catalog.json');
    if (isset($asset) && is_file($asset)) unlink($asset);
    if (is_dir($root . '/out/arquivos')) rmdir($root . '/out/arquivos');
    if (is_dir($root . '/out')) rmdir($root . '/out');
    if (is_file($root . '/a.json')) unlink($root . '/a.json');
    rmdir($root);
}
