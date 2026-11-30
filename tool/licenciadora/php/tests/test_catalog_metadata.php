<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/signed_catalog.php';

use function Cronos\Api\build_signed_catalog;

function check(bool $condition, string $message): void
{
    if (!$condition) {
        throw new RuntimeException($message);
    }
}

$secret = sodium_crypto_sign_secretkey(sodium_crypto_sign_keypair());
$items = build_signed_catalog([
    ['id' => 'ficha', 'titulo' => '', 'orgao' => '', 'banca' => str_repeat('=', 40),
        'cargo' => 'FICHA INFORMATIVA - EDITAL PREMIUM TRACK',
        'descricao' => 'POLÍCIA CIVIL (PCMG) - EDITAL 04/2024', 'tags' => ['edital pronto']],
    ['id' => 'propaganda', 'titulo' => 'SETEC', 'orgao' => 'SETEC', 'banca' => 'INDEPAC',
        'cargo' => 'Agente', 'descricao' => 'importe no seu Track Concursos e comece'],
], [], $secret)['payload']['editais'];

check($items[0]['orgao'] === 'POLÍCIA CIVIL (PCMG)', 'Órgão não derivado.');
check($items[0]['titulo'] === 'POLÍCIA CIVIL (PCMG)', 'Título não derivado.');
check($items[0]['banca'] === '' && $items[0]['cargo'] === '', 'Resíduo mantido.');
check($items[1]['descricao'] === 'SETEC - Agente', 'Marca mantida na descrição.');
check(stripos(json_encode($items), 'track') === false, 'Marca presente no catálogo.');

foreach ([
    ['id' => 'vazio', 'descricao' => 'sem padrão'],
    ['id' => 'marca', 'titulo' => 'Track Concursos', 'orgao' => 'X'],
] as $invalid) {
    try {
        build_signed_catalog([$invalid], [], $secret);
        throw new RuntimeException("Registro inválido aceito: {$invalid['id']}");
    } catch (InvalidArgumentException) {
    }
}

echo "Metadados do catálogo: OK\n";
