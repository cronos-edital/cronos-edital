<?php

declare(strict_types=1);

$source = dirname(__DIR__) . '/src/api.php';
if (!is_file($source)) {
    $source = dirname(__DIR__, 2) . '/cronos_api/src/api.php';
}
require $source;

$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
if (PHP_SAPI === 'cli-server' && is_string($path) &&
    preg_match('~^/(?:app\.js|styles\.css|vendor/[a-zA-Z0-9_./-]+\.(?:js|css|woff2?|png|jpe?g|svg))$~D', $path) &&
    !str_contains($path, '..')) {
    // No pacote, os assets estão ao lado do index.php. Em desenvolvimento,
    // continuam em web/. O servidor embutido não aplica o .htaccess do Apache.
    $root = is_file(__DIR__ . $path) ? __DIR__ : dirname(__DIR__, 2) . '/web';
    $asset = realpath($root . $path);
    $realRoot = realpath($root);
    if ($asset !== false && $realRoot !== false &&
        str_starts_with($asset, $realRoot . DIRECTORY_SEPARATOR) && is_file($asset)) {
        header_remove('X-Powered-By');
        header('X-Content-Type-Options: nosniff');
        header('Content-Type: ' . match (strtolower(pathinfo($asset, PATHINFO_EXTENSION))) {
            'js' => 'application/javascript; charset=utf-8',
            'css' => 'text/css; charset=utf-8',
            'woff' => 'font/woff', 'woff2' => 'font/woff2',
            'png' => 'image/png', 'jpg', 'jpeg' => 'image/jpeg',
            'svg' => 'image/svg+xml',
            default => 'application/octet-stream',
        });
        readfile($asset);
        return;
    }
    http_response_code(404);
    return;
}
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'GET' &&
    ($path === '/' || $path === '/index.html')) {
    header_remove('X-Powered-By');
    header('Content-Type: text/html; charset=utf-8');
    header('Cache-Control: no-store');
    header('X-Content-Type-Options: nosniff');
    header('Referrer-Policy: no-referrer');
    header("Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; font-src 'self'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'");
    $page = is_file(__DIR__ . '/panel.html')
        ? __DIR__ . '/panel.html' : dirname(__DIR__, 2) . '/web/index.html';
    readfile($page);
    return;
}

\Cronos\Api\serve('admin');
