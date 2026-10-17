<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/api.php';
require_once dirname(__DIR__) . '/src/catalog.php';

$pdo = \Cronos\Api\database();
$pdo->beginTransaction();
try {
    $insert = $pdo->prepare("INSERT INTO editais
        (id,titulo,orgao,banca,cargo,ano,descricao,pasta,arquivo,imagem,premium,salario,materias)
        VALUES (?,?,?,?,?,?,?,?,?,?,1,?,?)");
    $insert->execute(['local-catalogo','Edital Local','Órgão Local','Banca A','Cargo A','2026','',
        'local','local/edital.json','local/capa.png','R$ 3000','Português']);
    $insert->execute(['externo-catalogo','Duplicata local','Órgão Local','Banca A','Cargo A','2026','',
        'externo','externo/edital.json','','','']);
    $external = ['payload' => ['editais' => [
        ['id' => 'externo-catalogo', 'arquivo' => 'orgao/edital.json',
            'descricao' => 'Órgão Externo - EDITAL 2026', 'imagem' => 'orgao/capa.png'],
    ]], 'version' => 2, 'signature' => 'assinatura-exemplo'];
    $items = \Cronos\Api\catalog_list($pdo, $external);
    $byId = array_column($items, null, 'id');
    if (count(array_filter($items, static fn ($item) => $item['id'] === 'externo-catalogo')) !== 1 ||
        $byId['externo-catalogo']['titulo'] !== 'orgao' ||
        $byId['externo-catalogo']['ano'] !== '2026' ||
        $byId['local-catalogo']['titulo'] !== 'Edital Local' ||
        $byId['local-catalogo']['imagem'] !== '/local/capa.png') {
        throw new RuntimeException('Listagem de catálogo não corresponde ao contrato Dart.');
    }
    foreach (['../secret.json', '%2e%2e/secret.json', 'https://example.com/a.json',
        'other.txt', '//evil.com/a.json'] as $bad) {
        try {
            \Cronos\Api\catalog_path($bad);
            throw new RuntimeException("Caminho inseguro aceito: $bad");
        } catch (InvalidArgumentException $expected) {
            // Caminho não deve alcançar a origem remota.
        }
    }
    if (\Cronos\Api\catalog_path('orgao/edital.json') !== 'orgao/edital.json') {
        throw new RuntimeException('Caminho relativo legítimo recusado.');
    }
    if (\Cronos\Api\catalog_payload($external)['editais'][0]['id'] !== 'externo-catalogo') {
        throw new RuntimeException('Envelope assinado alterado.');
    }
    $pdo->rollBack();
    echo 'Catálogo externo, local, deduplicação e caminhos seguros: OK.' . PHP_EOL;
} catch (Throwable $error) {
    $pdo->rollBack();
    throw $error;
}
