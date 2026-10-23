<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/signed_catalog.php';

use function Cronos\Api\build_signed_catalog;
use function Cronos\Api\canonical_json;

$snapshot = json_decode(file_get_contents((string) getenv('CRONOS_SNAPSHOT_PATH')), true, 32, JSON_THROW_ON_ERROR);
$pair = sodium_crypto_sign_keypair();
$secret = sodium_crypto_sign_secretkey($pair);
$public = sodium_crypto_sign_publickey($pair);
$catalog = build_signed_catalog($snapshot['editais'], [], $secret);
if (count($catalog['payload']['editais']) !== 116 ||
    count(array_unique(array_column($catalog['payload']['editais'], 'id'))) !== 116) {
    throw new RuntimeException('Os 116 registros não foram preservados.');
}
foreach ($catalog['payload']['editais'] as $item) {
    if ($item['estado'] !== 'pendente' || isset($item['arquivo']) || isset($item['imagem']) ||
        isset($item['sha256']) || isset($item['tamanhoBytes'])) {
        throw new RuntimeException('Item pendente tornou-se instalável.');
    }
}
$payload = canonical_json($catalog['payload']);
if (!sodium_crypto_sign_verify_detached(base64_decode(strtr($catalog['signature'], '-_', '+/')), $payload, $public)) {
    throw new RuntimeException('Assinatura inválida.');
}
if (canonical_json(['version'=>1, 'editais'=>[['titulo'=>'Órgão', 'id'=>'x']]]) !==
    '{"editais":[{"id":"x","titulo":"Órgão"}],"version":1}') {
    throw new RuntimeException('Canonicalização divergente.');
}
try {
    build_signed_catalog([$snapshot['editais'][0], $snapshot['editais'][0]], [], $secret);
    throw new RuntimeException('Duplicata aceita.');
} catch (InvalidArgumentException $expected) {
}
try {
    build_signed_catalog($snapshot['editais'], ['nao-existe' => '/inexistente'], $secret);
    throw new RuntimeException('Arquivo ausente aceito.');
} catch (InvalidArgumentException $expected) {
}
echo "116 pendentes, assinatura, canonicalização e validação: OK\n";
