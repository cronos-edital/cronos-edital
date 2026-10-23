<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/signed_catalog.php';

use function Cronos\Api\stage_signed_catalog;

if (PHP_SAPI !== 'cli' || $argc !== 5) {
    fwrite(STDERR, "Uso: php build_catalog.php SNAPSHOT.json CHAVE_PRIVADA.bin REVISOES.json|- NOVO_STAGING\n");
    exit(2);
}
[$script, $snapshotPath, $keyPath, $reviewedPath, $outputDir] = $argv;
try {
    clearstatcache(true, $keyPath);
    if (!is_file($keyPath) || is_link($keyPath) || (fileperms($keyPath) & 0077) !== 0) {
        throw new InvalidArgumentException('Chave privada ausente ou permissões inseguras (exige 0600).');
    }
    $key = file_get_contents($keyPath);
    if ($key === false || strlen($key) !== SODIUM_CRYPTO_SIGN_SECRETKEYBYTES) {
        throw new InvalidArgumentException('Chave Ed25519 inválida.');
    }
    $snapshot = json_decode(file_get_contents($snapshotPath), true, 32, JSON_THROW_ON_ERROR);
    $reviewed = $reviewedPath === '-' ? [] : json_decode(file_get_contents($reviewedPath), true, 32, JSON_THROW_ON_ERROR);
    if (!is_array($snapshot) || !is_array($snapshot['editais'] ?? null) || !is_array($reviewed)) {
        throw new InvalidArgumentException('Snapshot ou revisões inválidos.');
    }
    $envelope = stage_signed_catalog($snapshot['editais'], $reviewed, $key, $outputDir);
    fwrite(STDOUT, count($envelope['payload']['editais']) . " registros preparados em staging.\n");
} catch (Throwable $error) {
    fwrite(STDERR, "Falha ao preparar catálogo: " . $error->getMessage() . "\n");
    exit(1);
} finally {
    if (isset($key) && is_string($key)) sodium_memzero($key);
}
