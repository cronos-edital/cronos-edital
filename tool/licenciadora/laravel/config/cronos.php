<?php

return [
    'api_host' => env('CRONOS_API_HOST', 'api.tapiocageek.com.br'),
    'admin_host' => env('CRONOS_ADMIN_HOST', 'admin.tapiocageek.com.br'),
    'license_private_key' => env('LICENSE_PRIVATE_KEY'),
    'catalog_dir' => env('CRONOS_CATALOG_DIR'),
    'catalog_public_key' => env('CRONOS_CATALOG_PUBLIC_KEY'),
    // IPs ou faixas CIDR dos proxies (ex.: Cloudflare), separados por vírgula.
    // Vazio: nenhum cabeçalho X-Forwarded-* é aceito.
    // Contato publicado nos textos legais (#49).
    'contact_email' => env('CRONOS_CONTACT_EMAIL', ''),
    // Correção por IA (#35): só liga com a variável e a chave. Gera custo por uso.
    'correction' => [
        'enabled' => (bool) env('CRONOS_CORRECTION_ENABLED', false),
        'api_key' => env('ANTHROPIC_API_KEY', ''),
        'model' => env('CRONOS_CORRECTION_MODEL', 'claude-opus-5-5'),
        'monthly_limit' => (int) env('CRONOS_CORRECTION_MONTHLY_LIMIT', 10),
    ],
    // Ranking (#38): só ligar depois de aprovar a revisão de privacidade e criar a tabela.
    'ranking_enabled' => (bool) env('CRONOS_RANKING_ENABLED', false),
    'trusted_proxies' => array_values(array_filter(array_map('trim',
        explode(',', (string) env('CRONOS_TRUSTED_PROXIES', ''))))),
];
