<?php

declare(strict_types=1);

namespace Cronos\Api;

use PDO;

/** Matches the 120000 successive SHA-256 digests used by BancoLicencas. */
function password_hash_legacy(string $password, string $salt): string
{
    $value = $salt . ':' . $password;
    for ($i = 0; $i < 120000; ++$i) {
        $value = hash('sha256', $value, true);
    }
    return base64url($value);
}

function base64url(string $bytes): string
{
    return strtr(base64_encode($bytes), '+/', '-_');
}

function verify_password_legacy(string $password, string $salt, string $expected): bool
{
    return hash_equals($expected, password_hash_legacy($password, $salt));
}

/** @return array<string, mixed>|null */
function authenticate(PDO $pdo, string $email, string $password): ?array
{
    $statement = $pdo->prepare('SELECT * FROM usuarios WHERE email = ? AND ativo = 1 LIMIT 1');
    $statement->execute([mb_strtolower(trim($email))]);
    $row = $statement->fetch();
    if (!$row || !verify_password_legacy($password, $row['senha_salt'], $row['senha_hash'])) {
        return null;
    }
    return user_json($row);
}

/** @return array<string, mixed> */
function user_json(array $row): array
{
    return [
        'id' => (int) $row['id'],
        'nome' => $row['nome'],
        'email' => $row['email'],
        'papel' => $row['papel'],
        'planoDias' => $row['plano_dias'] === null ? null : (int) $row['plano_dias'],
    ];
}

function session_duration(PDO $pdo): int
{
    $statement = $pdo->query("SELECT valor FROM configuracoes_site WHERE chave = 'tempo_sessao_horas'");
    $value = $statement->fetchColumn();
    if ($value === false || trim((string) $value) === '') {
        return 12;
    }
    $hours = filter_var($value, FILTER_VALIDATE_INT);
    if ($hours === false || $hours < 1 || $hours > 168) {
        throw new \RuntimeException('Duração de sessão inválida.');
    }
    return $hours;
}

function create_session(PDO $pdo, int $userId, int $hours): string
{
    $token = base64url(random_bytes(32));
    $expires = gmdate('Y-m-d H:i:s', time() + $hours * 3600);
    $statement = $pdo->prepare('INSERT INTO sessoes (token_hash, usuario_id, expira_em) VALUES (?, ?, ?)');
    $statement->execute([hash('sha256', $token), $userId, $expires]);
    return $token;
}

/** @return array<string, mixed>|null */
function current_user(PDO $pdo, ?string $token): ?array
{
    if ($token === null || $token === '') {
        return null;
    }
    $statement = $pdo->prepare('SELECT u.* FROM sessoes s JOIN usuarios u ON u.id = s.usuario_id '
        . 'WHERE s.token_hash = ? AND s.expira_em > UTC_TIMESTAMP(6) AND u.ativo = 1');
    $statement->execute([hash('sha256', $token)]);
    $row = $statement->fetch();
    return $row ? user_json($row) : null;
}

function delete_session(PDO $pdo, ?string $token): void
{
    if ($token === null || $token === '') {
        return;
    }
    $statement = $pdo->prepare('DELETE FROM sessoes WHERE token_hash = ?');
    $statement->execute([hash('sha256', $token)]);
}
