<?php

return [
    'api_host' => env('CRONOS_API_HOST', 'api.tapiocageek.com.br'),
    'admin_host' => env('CRONOS_ADMIN_HOST', 'admin.tapiocageek.com.br'),
    'license_private_key' => env('LICENSE_PRIVATE_KEY'),
    'catalog_dir' => env('CRONOS_CATALOG_DIR'),
    'catalog_public_key' => env('CRONOS_CATALOG_PUBLIC_KEY'),
    // IPs ou faixas CIDR dos proxies (ex.: Cloudflare), separados por vírgula.
    // Vazio: nenhum cabeçalho X-Forwarded-* é aceito.
    'trusted_proxies' => array_values(array_filter(array_map('trim',
        explode(',', (string) env('CRONOS_TRUSTED_PROXIES', ''))))),
];
