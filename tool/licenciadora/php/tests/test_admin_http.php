<?php

declare(strict_types=1);

require dirname(__DIR__) . '/src/api.php';

$pdo = \Cronos\Api\database();
$salt = \Cronos\Api\base64url(random_bytes(16));
$password = 'senha-de-teste-painel';
$email = 'http-panel-test@example.com';
$statement = $pdo->prepare("INSERT INTO usuarios (nome,email,senha_hash,senha_salt,papel,criado_em)
    VALUES ('Admin HTTP',?,?,?,'ADMIN',UTC_TIMESTAMP(6))");
$statement->execute([$email,\Cronos\Api\password_hash_legacy($password,$salt),$salt]);
$id = (int) $pdo->lastInsertId();

function request(string $path, string $method = 'GET', ?string $body = null, array $headers = []): array
{
    $url = 'http://127.0.0.1:58081' . $path;
    $context = stream_context_create(['http' => ['method'=>$method,
        'header'=>implode("\r\n", $headers), 'content'=>$body ?? '',
        'ignore_errors'=>true, 'timeout'=>12]]);
    $result = file_get_contents($url, false, $context);
    return [(int) (preg_match('~HTTP/\S+ (\d+)~', $http_response_header[0], $m) ? $m[1] : 0),
        $result, $http_response_header];
}

try {
    [$status, $html] = request('/');
    if ($status !== 200 || !str_contains($html, '<title>Licenças | Cronos Edital</title>') ||
        request('/app.js')[0] !== 200 || request('/styles.css')[0] !== 200 ||
        request('/vendor/bootstrap/bootstrap.min.css')[0] !== 200 ||
        request('/vendor/bootstrap-icons/fonts/bootstrap-icons.woff2')[0] !== 200 ||
        request('/vendor/../src/api.php')[0] === 200 ||
        request('/api/admin/usuarios')[0] !== 401) {
        throw new RuntimeException('Painel estático ou acesso não autenticado inválido.');
    }
    [$status, $body, $headers] = request('/api/login','POST',
        json_encode(['email'=>$email,'senha'=>$password]), ['Content-Type: application/json']);
    $cookies = array_values(array_filter($headers, static fn ($h)=>str_starts_with(strtolower($h),'set-cookie:')));
    if ($status !== 200 || count($cookies) !== 1 ||
        !str_contains($cookies[0], 'secure') || !str_contains($cookies[0], 'HttpOnly') ||
        !str_contains($cookies[0], 'SameSite=Strict')) {
        throw new RuntimeException('Cookie do painel não é seguro.');
    }
    preg_match('/sessao=([^;]+)/', $cookies[0], $matches);
    $cookie = 'Cookie: sessao=' . $matches[1];
    [$authorized, $body] = request('/api/admin/usuarios', 'GET', null, [$cookie]);
    if ($authorized !== 200 || !is_array(json_decode($body, true))) {
        throw new RuntimeException('Lista administrativa autenticada falhou.');
    }
    [$blocked] = request('/api/admin/usuarios', 'POST', '{}',
        [$cookie,'Content-Type: application/json','Origin: https://invasor.example']);
    if ($blocked !== 403) throw new RuntimeException('Origem externa aceita.');
    request('/api/logout', 'POST', '', [$cookie]);
    if (request('/api/admin/usuarios','GET',null,[$cookie])[0] !== 401) {
        throw new RuntimeException('Sessão permaneceu ativa após logout.');
    }
    echo 'Painel HTTP: HTML, assets, login, autorização, CSRF, logout: OK.' . PHP_EOL;
} finally {
    $pdo->prepare('DELETE FROM sessoes WHERE usuario_id=?')->execute([$id]);
    $pdo->prepare('DELETE FROM usuarios WHERE id=?')->execute([$id]);
}
