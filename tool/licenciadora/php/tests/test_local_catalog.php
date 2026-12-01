<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/catalog.php';
require dirname(__DIR__) . '/src/signed_catalog.php';

$pair = sodium_crypto_sign_keypair();
putenv('CRONOS_CATALOG_PUBLIC_KEY=' . base64_encode(sodium_crypto_sign_publickey($pair)));
$envelope = \Cronos\Api\build_signed_catalog([['id' => 'x', 'titulo' => 'T', 'orgao' => 'O']], [], sodium_crypto_sign_secretkey($pair));

$root = sys_get_temp_dir() . '/cronos-catalog-' . bin2hex(random_bytes(6));
mkdir($root);
putenv('CRONOS_CATALOG_DIR=' . $root);
try {
    file_put_contents($root . '/catalog.json', json_encode($envelope, JSON_THROW_ON_ERROR));
    $catalog = \Cronos\Api\catalog_source();
    if (count($catalog['payload']['editais']) !== 1 || $catalog['version'] !== 1) {
        throw new RuntimeException('Manifesto local não servido.');
    }
    foreach (['../secret.json', '%2e%2e/secret.json', '//elsewhere/x.json'] as $bad) {
        try {
            \Cronos\Api\catalog_fetch($bad);
            throw new RuntimeException('Escape de diretório aceito.');
        } catch (InvalidArgumentException $expected) {
        }
    }
    try {
        \Cronos\Api\catalog_fetch('arquivos/' . str_repeat('a', 64) . '.json');
        throw new RuntimeException('Arquivo ausente aceito.');
    } catch (RuntimeException $expected) {
    }
    $tampered = $envelope;
    $tampered['payload']['editais'][0]['id'] = 'fraude';
    file_put_contents($root . '/catalog.json', json_encode($tampered, JSON_THROW_ON_ERROR));
    try {
        \Cronos\Api\catalog_source();
        throw new RuntimeException('Catálogo adulterado aceito.');
    } catch (InvalidArgumentException $expected) {
    }
    file_put_contents($root . '/catalog.json', json_encode($envelope, JSON_THROW_ON_ERROR));
    echo "Catálogo local e bloqueio de traversal: OK\n";
} finally {
    unlink($root . '/catalog.json');
    rmdir($root);
}
