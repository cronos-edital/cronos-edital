<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/api.php';
require_once dirname(__DIR__) . '/src/admin.php';

$pdo = \Cronos\Api\database();
$pdo->beginTransaction();
try {
    if (\Cronos\Api\respond('GET','/api/admin/usuarios','',$pdo,null,'admin')[0] !== 401 ||
        \Cronos\Api\respond('GET','/api/admin/usuarios','',$pdo,null,'public')[0] !== 403) {
        throw new RuntimeException('Rota administrativa exposta.');
    }
    [$createdStatus, $created] = \Cronos\Api\admin_route($pdo, 'POST','/api/admin/usuarios',
        ['nome'=>'Painel Teste','email'=>'panel-test@example.com','senha'=>'senha-longa-teste','planoDias'=>30]);
    if ($createdStatus !== 201 || $created['papel'] !== 'USUARIO') {
        throw new RuntimeException('Criação de usuário falhou.');
    }
    [$listedStatus, $listed] = \Cronos\Api\admin_route($pdo, 'GET','/api/admin/usuarios', []);
    if ($listedStatus !== 200 || !in_array('panel-test@example.com', array_column($listed, 'email'), true)) {
        throw new RuntimeException('Lista de usuários falhou.');
    }
    $id = $created['id'];
    [$editedStatus, $edited] = \Cronos\Api\admin_route($pdo, 'PUT',"/api/admin/usuarios/$id",
        ['nome'=>'Painel Editado','email'=>'panel-test@example.com','planoDias'=>90,'ativo'=>false]);
    if ($editedStatus !== 200 || $edited['nome'] !== 'Painel Editado' || $edited['ativo'] !== false) {
        throw new RuntimeException('Edição de usuário falhou.');
    }
    [$patchedStatus, $patched] = \Cronos\Api\admin_route($pdo, 'PATCH', "/api/admin/usuarios/$id",
        ['ativo'=>true]);
    if ($patchedStatus !== 200 || $patched['ativo'] !== true || $patched['nome'] !== 'Painel Editado') {
        throw new RuntimeException('PATCH do admin móvel não preservou o restante do usuário.');
    }
    \Cronos\Api\admin_route($pdo, 'PATCH', "/api/admin/usuarios/$id", ['ativo'=>false]);
    [$configStatus, $config] = \Cronos\Api\admin_route($pdo, 'PUT','/api/admin/configuracoes',
        ['nomeSite'=>'Cronos Local', 'tempoSessaoHoras'=>24]);
    if ($configStatus !== 200 || $config['nomeSite'] !== 'Cronos Local' ||
        \Cronos\Api\admin_route($pdo,'GET','/api/admin/configuracoes',[])[1]['tempoSessaoHoras'] !== 24 ||
        \Cronos\Api\admin_route($pdo,'PUT','/api/admin/configuracoes',['desconhecida'=>'x'])[0] !== 400) {
        throw new RuntimeException('Configuração não foi validada ou persistida.');
    }
    [$editalStatus, $edital] = \Cronos\Api\admin_route($pdo, 'POST','/api/admin/editais',
        ['titulo'=>'Edital Novo','orgao'=>'Órgão','banca'=>'Banca','cargo'=>'Analista',
         'ano'=>'2026','arquivo'=>'edital.json','premium'=>true,'materias'=>'Português']);
    $editalId = $edital['id'] ?? '';
    if ($editalStatus !== 201 || $editalId === '' ||
        \Cronos\Api\admin_route($pdo,'GET','/api/admin/editais',[])[0] !== 200 ||
        \Cronos\Api\admin_route($pdo,'PUT',"/api/admin/editais/$editalId",['titulo'=>'Novo nome','arquivo'=>'edital.json'])[1]['id'] !== $editalId ||
        \Cronos\Api\admin_route($pdo,'DELETE',"/api/admin/editais/$editalId",[])[0] !== 200) {
        throw new RuntimeException('CRUD de editais falhou.');
    }
    if (\Cronos\Api\admin_route($pdo,'GET','/api/admin/leads',[])[0] !== 200 ||
        \Cronos\Api\admin_route($pdo,'GET','/api/admin/editais-candidatos',[])[0] !== 200) {
        throw new RuntimeException('Listas do painel falharam.');
    }
    $pdo->prepare("INSERT INTO editais_candidatos (titulo,resumo,link_fonte,fonte,publicado_em,cargo,salario)
        VALUES (?,?,?,?,?,?,?)")->execute(['Candidato Teste','Resumo','https://example.com/candidato-test','fonte','2026-10-16','Analista','R$ 1000']);
    $candidateId = (int) $pdo->lastInsertId();
    [$approvedStatus, $approved] = \Cronos\Api\admin_route($pdo,'POST',
        "/api/admin/editais-candidatos/$candidateId/aprovar", ['titulo'=>'Edital aprovado','orgao'=>'Órgão']);
    if ($approvedStatus !== 200 || $approved['id'] !== "candidato-$candidateId" ||
        \Cronos\Api\admin_route($pdo,'POST',"/api/admin/editais-candidatos/$candidateId/aprovar",[])[0] !== 409) {
        throw new RuntimeException('Aprovação idempotente falhou.');
    }
    $pdo->prepare("INSERT INTO editais_candidatos (titulo,resumo,link_fonte,fonte,publicado_em,cargo,salario)
        VALUES (?,?,?,?,?,'','')")->execute(['Outro Teste','Resumo','https://example.com/rejeitar-test','fonte','2026-10-16']);
    $rejectId = (int) $pdo->lastInsertId();
    if (\Cronos\Api\admin_route($pdo,'POST',"/api/admin/editais-candidatos/$rejectId/rejeitar",[])[0] !== 200) {
        throw new RuntimeException('Rejeição de candidato falhou.');
    }
    $pdo->prepare('INSERT INTO dispositivos (usuario_id,device_hash,criado_em,liberado) VALUES (?, ?, UTC_TIMESTAMP(6),1)')
        ->execute([$id, 'DEVICE-PANEL-TEST-AAAA']);
    $deviceId = (int) $pdo->lastInsertId();
    $pdo->prepare('INSERT INTO licencas (usuario_id,dispositivo_id,codigo,plano_dias,emitido_em,valido_ate) VALUES (?,?,?,30,UTC_TIMESTAMP(6),DATE_ADD(UTC_TIMESTAMP(6), INTERVAL 30 DAY))')
        ->execute([$id,$deviceId,'test-license']);
    [$blockedNotification] = \Cronos\Api\admin_route($pdo,'POST',
        "/api/admin/usuarios/$id/notificacoes-editais", ['editalId'=>"candidato-$candidateId"]);
    if ($blockedNotification !== 409) throw new RuntimeException('Notificação enviada a usuário inativo.');
    $pdo->prepare('UPDATE usuarios SET ativo=1 WHERE id=?')->execute([$id]);
    [$notificationStatus, $notification] = \Cronos\Api\admin_route($pdo,'POST',
        "/api/admin/usuarios/$id/notificacoes-editais", ['editalId'=>"candidato-$candidateId"]);
    if ($notificationStatus !== 201 || $notification['edital_id'] !== "candidato-$candidateId") {
        throw new RuntimeException('Envio de notificação falhou.');
    }
    $pdo->rollBack();
} catch (Throwable $error) {
    $pdo->rollBack();
    throw $error;
}
