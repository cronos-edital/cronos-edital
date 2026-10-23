<?php

declare(strict_types=1);

namespace Cronos\Api;

require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/catalog.php';
require_once __DIR__ . '/admin.php';
require_once __DIR__ . '/notifications.php';

use JsonException;
use PDO;
use RuntimeException;
use Throwable;

function database(): PDO
{
    $host = getenv('CRONOS_DB_HOST');
    $name = getenv('CRONOS_DB_NAME');
    $user = getenv('CRONOS_DB_USER');
    $password = getenv('CRONOS_DB_PASSWORD');
    if ($host === false || $host === '' || $name === false || $name === '' ||
        $user === false || $user === '' || $password === false) {
        throw new RuntimeException('Banco não configurado.');
    }
    $pdo = new PDO(
        sprintf('mysql:host=%s;dbname=%s;charset=utf8mb4', $host, $name),
        $user,
        $password,
        [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_EMULATE_PREPARES => false,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        ],
    );
    $pdo->exec("SET time_zone = '+00:00'");
    return $pdo;
}

/** @return array{0: int, 1: array<string, mixed>, 2?: string, 3?: int} */
function respond(string $method, string $path, string $body, PDO $pdo, ?string $token = null,
    string $mode = 'public', ?string $bearer = null, ?string $deviceCode = null): array
{
    if (str_starts_with($path, '/api/dispositivo/notificacoes-editais')) {
        if ($mode !== 'public') return [403, ['erro' => 'Acesso não permitido.']];
        return device_notifications($pdo, $method, $path, $bearer, $deviceCode);
    }
    if ($method === 'POST' && $path === '/api/login') {
        try {
            $data = json_decode($body, true, 32, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            return [400, ['erro' => 'JSON inválido.']];
        }
        if (!is_array($data) || !is_string($data['email'] ?? null) || !is_string($data['senha'] ?? null)) {
            return [400, ['erro' => 'Dados inválidos.']];
        }
        $user = authenticate($pdo, $data['email'], $data['senha']);
        if ($user === null) {
            return [401, ['erro' => 'E-mail ou senha inválidos.']];
        }
        if (($mode === 'public' && $user['papel'] !== 'USUARIO') ||
            ($mode === 'admin' && $user['papel'] !== 'ADMIN')) {
            return [403, ['erro' => 'Acesso não permitido.']];
        }
        $hours = session_duration($pdo);
        $session = create_session($pdo, $user['id'], $hours);
        return [200, $user, $session, $hours];
    }
    if ($method === 'GET' && $path === '/api/me') {
        return [200, current_user($pdo, $token) ?? ['autenticado' => false]];
    }
    if ($method === 'POST' && $path === '/api/logout') {
        delete_session($pdo, $token);
        return [200, ['ok' => true]];
    }
    if (($method === 'GET' || $method === 'POST') && $path === '/api/minha-licenca') {
        if ($mode !== 'public') return [403, ['erro' => 'Acesso não permitido.']];
        $user = current_user($pdo, $token);
        if ($user === null) return [401, ['erro' => 'Faça login para continuar.']];
        if ($user['papel'] !== 'USUARIO') return [403, ['erro' => 'Acesso não permitido.']];
        if ($method === 'GET') return [200, my_license($pdo, (int) $user['id'])];
        try {
            $data = json_decode($body, true, 32, JSON_THROW_ON_ERROR);
            if (!is_array($data) || !is_string($data['deviceCode'] ?? null)) {
                return [400, ['erro' => 'Informe o deviceCode.']];
            }
            return register_device($pdo, (int) $user['id'], $data['deviceCode']);
        } catch (JsonException|\InvalidArgumentException $error) {
            return [400, ['erro' => $error->getMessage()]];
        } catch (\DomainException $error) {
            return [409, ['erro' => $error->getMessage()]];
        }
    }
    if (($method === 'GET' || $method === 'POST') && parse_url($path, PHP_URL_PATH) === '/api/premium/cota') {
        if ($mode !== 'public') return [403, ['erro' => 'Acesso não permitido.']];
        try {
            if ($method === 'GET') {
                parse_str((string) parse_url($path, PHP_URL_QUERY), $params);
                $deviceCode = $params['deviceCode'] ?? null;
            } else {
                $params = json_decode($body, true, 32, JSON_THROW_ON_ERROR);
                $deviceCode = is_array($params) ? ($params['deviceCode'] ?? null) : null;
            }
            if (!is_string($deviceCode) || trim($deviceCode) === '' || strlen($deviceCode) > 255) {
                return [400, ['erro' => 'Informe o deviceCode.']];
            }
            $deviceCode = trim($deviceCode);
            $month = gmdate('Y-m');
            $count = static function () use ($pdo, $deviceCode, $month): int {
                $query = $pdo->prepare('SELECT COUNT(*) FROM uso_premium_gratuito WHERE device_code=? AND mes_referencia=?');
                $query->execute([$deviceCode, $month]);
                return (int) $query->fetchColumn();
            };
            if ($method === 'GET') {
                $used = $count();
                return [200, ['mes'=>$month, 'usados'=>$used, 'limite'=>3, 'restantes'=>max(0, 3-$used)]];
            }
            $editalId = $params['editalId'] ?? null;
            if (!is_string($editalId) || trim($editalId) === '' || strlen($editalId) > 255) {
                return [400, ['erro' => 'Informe o editalId.']];
            }
            $editalId = trim($editalId);
            // MySQL advisory lock serializa a decisão por aparelho/mês entre requisições.
            $lock = hash('sha256', $deviceCode . ':' . $month);
            $acquire = $pdo->prepare('SELECT GET_LOCK(?, 5)');
            $acquire->execute([$lock]);
            if ((int) $acquire->fetchColumn() !== 1) return [503, ['erro'=>'Cota temporariamente indisponível.']];
            try {
                $existing = $pdo->prepare('SELECT 1 FROM uso_premium_gratuito WHERE device_code=? AND mes_referencia=? AND edital_id=?');
                $existing->execute([$deviceCode, $month, $editalId]);
                $used = $count();
                $alreadyUsed = $existing->fetchColumn() !== false;
                $allowed = $alreadyUsed || $used < 3;
                if ($allowed && !$alreadyUsed) {
                    $insert = $pdo->prepare('INSERT IGNORE INTO uso_premium_gratuito (device_code,mes_referencia,edital_id) VALUES (?,?,?)');
                    $insert->execute([$deviceCode, $month, $editalId]);
                    $used = $count();
                }
                return [$allowed ? 200 : 403, ['permitido'=>$allowed, 'mes'=>$month,
                    'usados'=>$used, 'restantes'=>max(0, 3-$used)]];
            } finally {
                $release = $pdo->prepare('SELECT RELEASE_LOCK(?)');
                $release->execute([$lock]);
            }
        } catch (JsonException $error) {
            return [400, ['erro' => 'JSON inválido.']];
        }
    }
    if (str_starts_with($path, '/api/admin/')) {
        if ($mode !== 'admin') return [403, ['erro' => 'Acesso não permitido.']];
        $user = current_user($pdo, $token);
        if ($user === null) return [401, ['erro' => 'Faça login para continuar.']];
        if ($user['papel'] !== 'ADMIN') return [403, ['erro' => 'Acesso não permitido.']];
        if (in_array($method, ['POST', 'PUT', 'PATCH'], true)) {
            try {
                $data = json_decode($body, true, 32, JSON_THROW_ON_ERROR);
            } catch (JsonException) {
                return [400, ['erro' => 'JSON inválido.']];
            }
            if (!is_array($data) || array_is_list($data)) return [400, ['erro' => 'Dados inválidos.']];
        } else {
            $data = [];
        }
        return admin_route($pdo, $method, $path, $data);
    }
    if ($method === 'GET' && $path === '/api/editais-premium-gratis' && $mode === 'public') {
        return [200, catalog_list($pdo)];
    }
    if ($method === 'GET' && $path === '/api/meus-editais-premium') {
        $user = current_user($pdo, $token);
        if ($user === null) return [401, ['erro' => 'Faça login para continuar.']];
        if (($mode === 'public' && $user['papel'] !== 'USUARIO') ||
            ($mode === 'admin' && $user['papel'] !== 'ADMIN')) {
            return [403, ['erro' => 'Acesso não permitido.']];
        }
        return [200, catalog_list($pdo)];
    }
    if ($method === 'GET' && $path === '/api/health') {
        $pdo->query('SELECT 1')->fetchColumn();
        return [200, ['ok' => true]];
    }
    if ($method !== 'POST' || $path !== '/api/leads') {
        return [403, ['erro' => 'Acesso não permitido.']];
    }
    if (strlen($body) > 65536) {
        return [413, ['erro' => 'Corpo muito grande.']];
    }
    try {
        $data = json_decode($body, true, 32, JSON_THROW_ON_ERROR);
    } catch (JsonException) {
        return [400, ['erro' => 'JSON inválido.']];
    }
    if (!is_array($data) || array_is_list($data)) {
        return [400, ['erro' => 'JSON inválido.']];
    }
    foreach (['nome', 'email', 'whatsapp', 'origem'] as $field) {
        if (isset($data[$field]) && !is_string($data[$field])) {
            return [400, ['erro' => 'Dados inválidos.']];
        }
    }
    $name = trim($data['nome'] ?? '');
    $email = trim($data['email'] ?? '');
    $whatsapp = trim($data['whatsapp'] ?? '');
    $source = trim($data['origem'] ?? '');
    if ($name === '' || mb_strlen($name) > 120) {
        return [400, ['erro' => 'Informe o nome.']];
    }
    if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 160) {
        return [400, ['erro' => 'Informe um e-mail válido.']];
    }
    $digits = preg_replace('/[^0-9]/', '', $whatsapp);
    if (strlen($digits) < 10 || strlen($digits) > 13) {
        return [400, ['erro' => 'Informe um WhatsApp válido.']];
    }
    $statement = $pdo->prepare(
        'INSERT INTO leads_marketing (nome, email, whatsapp, origem) VALUES (?, ?, ?, ?)',
    );
    $statement->execute([$name, $email, $whatsapp, mb_substr($source, 0, 80)]);
    return [201, ['ok' => true]];
}

function serve(string $mode = 'public'): void
{
    header_remove('X-Powered-By');
    header('Cache-Control: no-store');
    header('X-Content-Type-Options: nosniff');
    header('Referrer-Policy: no-referrer');
    header('Content-Security-Policy: default-src \'none\'; frame-ancestors \'none\'');
    header('Content-Type: application/json; charset=utf-8');
    $origin = $_SERVER['HTTP_ORIGIN'] ?? '';
    if ($origin === 'https://cronos-edital.vercel.app') {
        header('Access-Control-Allow-Origin: ' . $origin);
        header('Vary: Origin');
    }
    $path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
    $method = $_SERVER['REQUEST_METHOD'] ?? 'GET';
    if (in_array($mode, ['public', 'admin'], true) && $method === 'GET' && is_string($path) &&
        ($path === '/catalog.json' || str_starts_with($path, '/arquivos/'))) {
        try {
            $safe = catalog_path(ltrim($path, '/'));
            if ($safe === 'catalog.json') {
                $body = json_encode(catalog_source(), JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
            } else {
                $body = catalog_fetch($safe);
            }
            $extension = strtolower(strrchr($safe, '.') ?: '');
            header('Content-Type: ' . match ($extension) {
                '.png' => 'image/png', '.jpg', '.jpeg' => 'image/jpeg',
                default => 'application/json; charset=utf-8',
            });
            header('Cache-Control: public, max-age=' . ($safe === 'catalog.json' ? '300' : '3600'));
            header('Access-Control-Allow-Origin: *');
            echo $body;
        } catch (Throwable $error) {
            error_log('Cronos catalog: ' . $error->getMessage());
            http_response_code(502);
            echo json_encode(['erro' => 'Catálogo indisponível.']);
        }
        return;
    }
    if ($method === 'OPTIONS' && $path === '/api/leads') {
        header('Access-Control-Allow-Methods: POST, OPTIONS');
        header('Access-Control-Allow-Headers: Content-Type');
        http_response_code(204);
        return;
    }
    try {
        $length = (int) ($_SERVER['CONTENT_LENGTH'] ?? 0);
        $cookie = $_COOKIE['sessao'] ?? null;
        $host = $_SERVER['HTTP_HOST'] ?? '';
        $sameOrigin = 'https://' . $host;
        if ($mode !== 'public' && $mode !== 'admin') {
            throw new \RuntimeException('Modo de serviço inválido.');
        }
        if (!in_array($method, ['GET', 'HEAD', 'OPTIONS'], true) && $origin !== '' &&
            $origin !== $sameOrigin && !($mode === 'public' && $path === '/api/leads' && $origin === 'https://cronos-edital.vercel.app')) {
            $result = [403, ['erro' => 'Origem não permitida.']];
        } elseif ($length > 65536) {
            $result = [413, ['erro' => 'Corpo muito grande.']];
        } elseif (!in_array($method, ['GET', 'HEAD'], true) &&
            !str_starts_with(strtolower($_SERVER['CONTENT_TYPE'] ?? ''), 'application/json') &&
            $path !== '/api/logout' &&
            !($method === 'PATCH' && preg_match(
                '~^/api/dispositivo/notificacoes-editais/[1-9][0-9]*/lida$~D', (string) $path))) {
            $result = [400, ['erro' => 'Content-Type inválido.']];
        } else {
            $body = file_get_contents('php://input', false, null, 0, 65537);
            $authorization = $_SERVER['HTTP_AUTHORIZATION'] ?? '';
            $bearer = preg_match('/^Bearer (\S+)$/D', $authorization, $match) ? $match[1] : null;
            $result = respond($method, $path === '/api/premium/cota'
                ? (string) ($_SERVER['REQUEST_URI'] ?? $path) : (string) $path,
                $body === false ? '' : $body, database(), $cookie, $mode,
                $bearer, $_SERVER['HTTP_X_DEVICE_CODE'] ?? null);
            if ($method === 'POST' && $path === '/api/login' && $result[0] === 200) {
                setcookie('sessao', $result[2], [
                    'expires' => time() + $result[3] * 3600,
                    'path' => '/', 'secure' => true, 'httponly' => true, 'samesite' => 'Strict',
                ]);
            } elseif ($method === 'POST' && $path === '/api/logout') {
                setcookie('sessao', '', [
                    'expires' => 1, 'path' => '/', 'secure' => true, 'httponly' => true, 'samesite' => 'Strict',
                ]);
            }
        }
    } catch (Throwable $error) {
        error_log('Cronos API: ' . $error->getMessage());
        $result = [503, ['erro' => 'Serviço indisponível.']];
    }
    http_response_code($result[0]);
    echo json_encode($result[1], JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE);
}
