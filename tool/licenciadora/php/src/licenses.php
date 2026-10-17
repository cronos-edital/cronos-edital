<?php

declare(strict_types=1);

namespace Cronos\Api;

use DomainException;
use PDO;
use RuntimeException;
use Throwable;

require_once __DIR__ . '/auth.php';

/** @return array{0: int, 1: array<string, string>} */
function register_device(PDO $pdo, int $userId, string $rawCode): array
{
    $code = strtoupper(trim($rawCode));
    if (!preg_match('/^[A-Z0-9_-]{22}$/D', $code)) {
        throw new \InvalidArgumentException('Código do dispositivo inválido.');
    }
    $nested = $pdo->inTransaction();
    if ($nested) {
        $pdo->exec('SAVEPOINT device_registration');
    } else {
        $pdo->beginTransaction();
    }
    try {
        $statement = $pdo->prepare("SELECT id FROM usuarios WHERE id = ? AND papel = 'USUARIO' AND ativo = 1 FOR UPDATE");
        $statement->execute([$userId]);
        if (!$statement->fetch()) {
            throw new DomainException('Usuário não encontrado.');
        }
        $statement = $pdo->prepare('SELECT usuario_id FROM dispositivos WHERE device_hash = ?');
        $statement->execute([$code]);
        $owner = $statement->fetchColumn();
        if ($owner !== false) {
            if ((int) $owner === $userId) {
                return finish_registration($pdo, $nested, 200, ['deviceCode' => $code, 'status' => 'ja_registrado']);
            }
            return finish_registration($pdo, $nested, 409, ['erro' => 'Este dispositivo já está vinculado a outra conta.',
                'codigo' => 'dispositivo_de_outro_usuario']);
        }
        $statement = $pdo->prepare('SELECT id FROM dispositivos WHERE usuario_id = ?');
        $statement->execute([$userId]);
        if ($statement->fetch()) {
            throw new DomainException('Esta conta já está vinculada a outro dispositivo.');
        }
        $statement = $pdo->prepare('INSERT INTO dispositivos (usuario_id,device_hash,criado_em) '
            . 'VALUES (?,?,UTC_TIMESTAMP(6))');
        $statement->execute([$userId, $code]);
        return finish_registration($pdo, $nested, 201, ['deviceCode' => $code, 'status' => 'pendente']);
    } catch (Throwable $error) {
        if ($nested) {
            $pdo->exec('ROLLBACK TO SAVEPOINT device_registration');
        } else {
            $pdo->rollBack();
        }
        throw $error;
    }
}

/** @return array{0: int, 1: array<string, string>} */
function finish_registration(PDO $pdo, bool $nested, int $status, array $payload): array
{
    if (!$nested) {
        $pdo->commit();
    }
    return [$status, $payload];
}

/** @return array<string, mixed> */
function my_license(PDO $pdo, int $userId): array
{
    $statement = $pdo->prepare('SELECT u.id,u.nome,u.email,u.plano_dias,d.device_hash,l.codigo,'
        . 'l.emitido_em,l.valido_ate,l.ativa FROM usuarios u '
        . 'LEFT JOIN dispositivos d ON d.usuario_id = u.id '
        . 'LEFT JOIN licencas l ON l.usuario_id = u.id AND l.ativa = 1 WHERE u.id = ?');
    $statement->execute([$userId]);
    $row = $statement->fetch();
    if (!$row) {
        return [];
    }
    foreach (['emitido_em', 'valido_ate'] as $key) {
        if ($row[$key] !== null) {
            $row[$key] = (new \DateTimeImmutable($row[$key], new \DateTimeZone('UTC')))
                ->format('Y-m-d\TH:i:s.u\Z');
        }
    }
    if ($row['ativa'] !== null) {
        $row['ativa'] = (bool) $row['ativa'];
    }
    $row['id'] = (int) $row['id'];
    $row['plano_dias'] = $row['plano_dias'] === null ? null : (int) $row['plano_dias'];
    return $row;
}

/** @return array<string, mixed> */
function grant_license(PDO $pdo, int $userId, string $privateSeed): array
{
    $decoded = base64_decode(strtr($privateSeed, '-_', '+/'), true);
    if ($decoded === false || strlen($decoded) !== SODIUM_CRYPTO_SIGN_SEEDBYTES) {
        throw new RuntimeException('Chave privada de licença não configurada.');
    }
    $nested = $pdo->inTransaction();
    if ($nested) {
        $pdo->exec('SAVEPOINT license_grant');
    } else {
        $pdo->beginTransaction();
    }
    try {
        $statement = $pdo->prepare("SELECT u.plano_dias,d.id AS dispositivo_id,d.device_hash,d.liberado
            FROM usuarios u JOIN dispositivos d ON d.usuario_id = u.id
            WHERE u.id = ? AND u.papel = 'USUARIO' AND u.ativo = 1 FOR UPDATE");
        $statement->execute([$userId]);
        $row = $statement->fetch();
        if (!$row) {
            throw new DomainException('Usuário ou dispositivo não encontrado.');
        }
        if ((bool) $row['liberado']) {
            throw new DomainException('Este dispositivo já foi liberado.');
        }
        $days = $row['plano_dias'] === null ? 365 : (int) $row['plano_dias'];
        if ($days < 1 || $days > 3650) {
            throw new \InvalidArgumentException('Validade da licença inválida.');
        }
        $issued = new \DateTimeImmutable('now', new \DateTimeZone('UTC'));
        $expires = $issued->modify('+' . $days . ' days');
        $products = [$days >= 365 ? 'premium_yearly' : 'premium_monthly'];
        $payload = json_encode(['deviceCode' => $row['device_hash'],
            'expiresAt' => $expires->format('Y-m-d\TH:i:s.u\Z'),
            'products' => $products], JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
        $keypair = sodium_crypto_sign_seed_keypair($decoded);
        $signature = sodium_crypto_sign_detached($payload, sodium_crypto_sign_secretkey($keypair));
        $code = base64url($payload) . '.' . base64url($signature);
        $pdo->prepare('UPDATE dispositivos SET liberado = 1 WHERE id = ?')->execute([$row['dispositivo_id']]);
        $pdo->prepare('INSERT INTO licencas (usuario_id,dispositivo_id,codigo,plano_dias,emitido_em,valido_ate) '
            . 'VALUES (?,?,?,?,?,?)')->execute([$userId, $row['dispositivo_id'], $code,
                $row['plano_dias'], $issued->format('Y-m-d H:i:s.u'), $expires->format('Y-m-d H:i:s.u')]);
        if (!$nested) {
            $pdo->commit();
        }
        return ['codigo' => $code, 'deviceCode' => $row['device_hash'],
            'emitidoEm' => $issued->format('Y-m-d\TH:i:s.u\Z'),
            'validoAte' => $expires->format('Y-m-d\TH:i:s.u\Z'), 'products' => $products];
    } catch (Throwable $error) {
        if ($nested) {
            $pdo->exec('ROLLBACK TO SAVEPOINT license_grant');
        } else {
            $pdo->rollBack();
        }
        throw $error;
    }
}
