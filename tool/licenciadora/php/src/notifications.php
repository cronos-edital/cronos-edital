<?php

declare(strict_types=1);

namespace Cronos\Api;

use PDO;

/** Device notifications are authorized against the active license stored in MySQL. */
function device_notifications(PDO $pdo, string $method, string $path, ?string $bearer, ?string $deviceCode): array
{
    if ($bearer === null || $bearer === '' || $deviceCode === null || $deviceCode === '') {
        return [401, ['erro' => 'Licença e dispositivo obrigatórios.']];
    }
    $statement = $pdo->prepare('SELECT d.id FROM licencas l JOIN dispositivos d ON d.id=l.dispositivo_id
        JOIN usuarios u ON u.id=l.usuario_id
        WHERE l.codigo=? AND d.device_hash=? AND l.ativa=1 AND d.liberado=1 AND u.ativo=1
        AND (l.valido_ate IS NULL OR l.valido_ate>UTC_TIMESTAMP(6)) LIMIT 1');
    $statement->execute([$bearer, strtoupper(trim($deviceCode))]);
    $id = $statement->fetchColumn();
    if ($id === false) return [403, ['erro' => 'Licença inválida ou expirada.']];

    $item = static function (array $row): array {
        $row['id'] = (int) $row['id'];
        foreach (['criado_em', 'lido_em'] as $field) {
            if ($row[$field] !== null) {
                $row[$field] = (new \DateTimeImmutable($row[$field], new \DateTimeZone('UTC')))
                    ->format('Y-m-d\TH:i:s.u\Z');
            }
        }
        return $row;
    };
    if ($method === 'GET' && $path === '/api/dispositivo/notificacoes-editais') {
        $statement = $pdo->prepare('SELECT id,edital_id,titulo,orgao,criado_em,lido_em FROM notificacoes_editais
            WHERE dispositivo_id=? ORDER BY criado_em DESC,id DESC LIMIT 100');
        $statement->execute([(int) $id]);
        $items = array_map($item, $statement->fetchAll());
        $unread = $pdo->prepare('SELECT COUNT(*) FROM notificacoes_editais WHERE dispositivo_id=? AND lido_em IS NULL');
        $unread->execute([(int) $id]);
        return [200, ['items' => $items, 'unreadCount' => (int) $unread->fetchColumn()]];
    }
    if ($method === 'PATCH' && preg_match('~^/api/dispositivo/notificacoes-editais/([1-9][0-9]*)/lida$~D', $path, $match)) {
        $pdo->prepare('UPDATE notificacoes_editais SET lido_em=COALESCE(lido_em,UTC_TIMESTAMP(6))
            WHERE id=? AND dispositivo_id=?')->execute([(int) $match[1], (int) $id]);
        $statement = $pdo->prepare('SELECT id,edital_id,titulo,orgao,criado_em,lido_em FROM notificacoes_editais
            WHERE id=? AND dispositivo_id=?');
        $statement->execute([(int) $match[1], (int) $id]);
        $row = $statement->fetch();
        return $row ? [200, $item($row)] : [404, ['erro' => 'Notificação não encontrada.']];
    }
    return [403, ['erro' => 'Acesso não permitido.']];
}
