<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/api.php';
require_once dirname(__DIR__) . '/src/licenses.php';

$pdo = \Cronos\Api\database();
$pdo->beginTransaction();
try {
    $createUser = $pdo->prepare("INSERT INTO usuarios (nome,email,senha_hash,senha_salt,papel,plano_dias,criado_em)
        VALUES (?, ?, 'hash', 'salt', 'USUARIO', 30, UTC_TIMESTAMP(6))");
    $createUser->execute(['Assinante Teste', 'test-license@example.com']);
    $id = (int) $pdo->lastInsertId();
    $device = 'ABCDEFGHIJKLMNOPQRSTUV';
    [$newStatus, $new] = \Cronos\Api\register_device($pdo, $id, $device);
    [$repeatStatus, $repeat] = \Cronos\Api\register_device($pdo, $id, $device);
    if ($newStatus !== 201 || $new['status'] !== 'pendente' ||
        $repeatStatus !== 200 || $repeat['status'] !== 'ja_registrado') {
        throw new RuntimeException('Registro idempotente falhou.');
    }
    $createUser->execute(['Outro Assinante', 'other-license@example.com']);
    $otherId = (int) $pdo->lastInsertId();
    [$deniedStatus, $denied] = \Cronos\Api\register_device($pdo, $otherId, $device);
    if ($deniedStatus !== 409 || isset($denied['deviceCode'])) {
        throw new RuntimeException('Vínculo alheio não foi recusado.');
    }
    $seed = str_repeat("\x01", 32);
    $license = \Cronos\Api\grant_license($pdo, $id, \Cronos\Api\base64url($seed));
    [$payload64, $signature64] = explode('.', $license['codigo']);
    $payload = base64_decode(strtr($payload64, '-_', '+/'), true);
    $signature = base64_decode(strtr($signature64, '-_', '+/'), true);
    $publicKey = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
    if (!sodium_crypto_sign_verify_detached($signature, $payload, $publicKey) ||
        json_decode($payload, true)['deviceCode'] !== $device ||
        $license['products'] !== ['premium_monthly']) {
        throw new RuntimeException('Licença Ed25519 incompatível.');
    }
    $current = \Cronos\Api\my_license($pdo, $id);
    if ($current['codigo'] !== $license['codigo']) {
        throw new RuntimeException('Licença não foi persistida.');
    }
    try {
        \Cronos\Api\grant_license($pdo, $id, \Cronos\Api\base64url($seed));
        throw new RuntimeException('Liberação duplicada foi aceita.');
    } catch (\DomainException $expected) {
        // A segunda liberação deve falhar.
    }
    $pdo->rollBack();
    echo 'Dispositivo, vínculo, assinatura Ed25519, persistência e duplicata: OK.' . PHP_EOL;
} catch (Throwable $error) {
    $pdo->rollBack();
    throw $error;
}
