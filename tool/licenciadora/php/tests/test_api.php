<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/api.php';
require_once dirname(__DIR__) . '/src/auth.php';

use function Cronos\Api\database;
use function Cronos\Api\respond;

$pdo = database();
$pdo->beginTransaction();
try {
    $count = (int) $pdo->query('SELECT COUNT(*) FROM leads_marketing')->fetchColumn();
    $cases = [
        ['GET', '/api/health', '', 200],
        ['POST', '/api/leads', '{', 400],
        ['POST', '/api/leads', '{}', 400],
        ['POST', '/api/leads', '{"nome":23}', 400],
        ['POST', '/api/leads', '{"nome":"Ana","email":"x@y.com","whatsapp":"11999999999"}', 201],
        ['GET', '/api/admin/usuarios', '', 403],
    ];
    foreach ($cases as [$method, $path, $body, $expected]) {
        [$status] = respond($method, $path, $body, $pdo);
        if ($status !== $expected) {
            throw new RuntimeException("$method $path: esperado $expected, obtido $status");
        }
    }
    $after = (int) $pdo->query('SELECT COUNT(*) FROM leads_marketing')->fetchColumn();
    if ($after !== $count + 1) {
        throw new RuntimeException('Lead não foi persistido.');
    }
    $pdo->exec("INSERT INTO usuarios (nome,email,senha_hash,senha_salt,papel,criado_em) VALUES
        ('Admin Teste','admin-test@example.com','dummy','dGVzdA==','ADMIN',UTC_TIMESTAMP(6))");
    $adminId = (int) $pdo->lastInsertId();
    $salt = 'dGVzdA==';
    $hash = \Cronos\Api\password_hash_legacy('senha-teste', $salt);
    $pdo->prepare('UPDATE usuarios SET senha_hash = ? WHERE id = ?')->execute([$hash, $adminId]);
    if (!\Cronos\Api\verify_password_legacy('senha-teste', $salt, $hash) ||
        \Cronos\Api\verify_password_legacy('errada', $salt, $hash)) {
        throw new RuntimeException('Verificação de senha falhou.');
    }
    $admin = \Cronos\Api\authenticate($pdo, 'ADMIN-TEST@example.com', 'senha-teste');
    if (($admin['papel'] ?? null) !== 'ADMIN' ||
        \Cronos\Api\authenticate($pdo, 'admin-test@example.com', 'errada') !== null) {
        throw new RuntimeException('Autenticação falhou.');
    }
    $token = \Cronos\Api\create_session($pdo, $adminId, 12);
    if (\Cronos\Api\current_user($pdo, $token)['id'] !== $adminId) {
        throw new RuntimeException('Sessão inválida.');
    }
    \Cronos\Api\delete_session($pdo, $token);
    if (\Cronos\Api\current_user($pdo, $token) !== null) {
        throw new RuntimeException('Logout falhou.');
    }
    [$loginStatus, $loginBody, $loginToken] = respond('POST', '/api/login',
        '{"email":"admin-test@example.com","senha":"senha-teste"}', $pdo, null, 'admin');
    if ($loginStatus !== 200 || $loginBody['id'] !== $adminId ||
        respond('GET', '/api/me', '', $pdo, $loginToken)[1]['id'] !== $adminId ||
        respond('POST', '/api/login', '{"email":"admin-test@example.com","senha":"senha-teste"}', $pdo)[0] !== 403) {
        throw new RuntimeException('Contrato de login HTTP falhou.');
    }
    [$licenseStatus, $licenseBody] = respond('GET', '/api/minha-licenca', '', $pdo, $loginToken);
    if ($licenseStatus !== 403) {
        throw new RuntimeException('Licença de usuário acessível ao admin.');
    }
    if (respond('POST', '/api/logout', '', $pdo, $loginToken)[0] !== 200 ||
        respond('GET', '/api/me', '', $pdo, $loginToken)[1] !== ['autenticado' => false]) {
        throw new RuntimeException('Contrato de logout HTTP falhou.');
    }
    $pdo->exec("INSERT INTO usuarios (nome,email,senha_hash,senha_salt,papel,criado_em) VALUES
        ('Cliente Teste','cliente-test@example.com','dummy','dGVzdA==','USUARIO',UTC_TIMESTAMP(6))");
    $clienteId = (int) $pdo->lastInsertId();
    $clienteToken = \Cronos\Api\create_session($pdo, $clienteId, 12);
    if (respond('GET', '/api/minha-licenca', '', $pdo)[0] !== 401 ||
        respond('GET', '/api/minha-licenca', '', $pdo, $clienteToken)[0] !== 200 ||
        respond('POST', '/api/minha-licenca', '{}', $pdo, $clienteToken)[0] !== 400) {
        throw new RuntimeException('Contrato de licença de assinante falhou.');
    }
    $deviceCode = 'ABCDEFGHIJKLMNOPQRSTUV';
    $month = gmdate('Y-m');
    for ($i = 1; $i <= 3; $i++) {
        [$status, $quota] = respond('POST', '/api/premium/cota',
            json_encode(['deviceCode'=>$deviceCode, 'editalId'=>"edital-$i"]), $pdo);
        if ($status !== 200 || $quota['usados'] !== $i || $quota['restantes'] !== 3-$i) {
            throw new RuntimeException('Contagem da cota Free falhou.');
        }
    }
    if (respond('POST', '/api/premium/cota',
        json_encode(['deviceCode'=>$deviceCode,'editalId'=>'edital-1']), $pdo)[0] !== 200 ||
        respond('POST', '/api/premium/cota',
        json_encode(['deviceCode'=>$deviceCode,'editalId'=>'edital-4']), $pdo)[0] !== 403 ||
        respond('GET', '/api/premium/cota?deviceCode='.$deviceCode, '', $pdo)[1]['usados'] !== 3 ||
        respond('POST', '/api/premium/cota', '{', $pdo)[0] !== 400) {
        throw new RuntimeException('Cota Free: idempotência, limite ou JSON inválido.');
    }
    $pdo->prepare('INSERT INTO dispositivos (usuario_id,device_hash,liberado,criado_em) VALUES (?, ?, 1, UTC_TIMESTAMP(6))')
        ->execute([$clienteId, $deviceCode]);
    $deviceId = (int) $pdo->lastInsertId();
    $pdo->prepare('INSERT INTO licencas (usuario_id,dispositivo_id,codigo,emitido_em,valido_ate,ativa) VALUES (?,?,?,UTC_TIMESTAMP(6),DATE_ADD(UTC_TIMESTAMP(6),INTERVAL 1 DAY),1)')
        ->execute([$clienteId, $deviceId, 'signed-token-test']);
    $pdo->prepare('INSERT INTO notificacoes_editais (usuario_id,dispositivo_id,edital_id,titulo,orgao) VALUES (?,?,?,?,?)')
        ->execute([$clienteId, $deviceId, 'edital-1', 'Edital', 'Órgão']);
    $notificationId = (int) $pdo->lastInsertId();
    if (respond('GET', '/api/dispositivo/notificacoes-editais', '', $pdo)[0] !== 401 ||
        respond('GET', '/api/dispositivo/notificacoes-editais', '', $pdo, null, 'public', 'wrong-token', $deviceCode)[0] !== 403 ||
        respond('GET', '/api/dispositivo/notificacoes-editais', '', $pdo, null, 'public', 'signed-token-test', $deviceCode)[1]['unreadCount'] !== 1 ||
        respond('PATCH', "/api/dispositivo/notificacoes-editais/$notificationId/lida", '', $pdo, null, 'public', 'signed-token-test', $deviceCode)[0] !== 200 ||
        respond('GET', '/api/dispositivo/notificacoes-editais', '', $pdo, null, 'public', 'signed-token-test', $deviceCode)[1]['unreadCount'] !== 0) {
        throw new RuntimeException('Notificações do dispositivo falharam.');
    }
    $pdo->rollBack();
} catch (Throwable $error) {
    $pdo->rollBack();
    throw $error;
}
