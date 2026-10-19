<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Catalog;
use App\Services\LegacyAuth;
use Illuminate\Http\Request;
use InvalidArgumentException;
use RuntimeException;

class CatalogController extends Controller
{
    public function __construct(private readonly Catalog $catalog, private readonly LegacyAuth $auth) {}

    public function myEditais(Request $request)
    {
        $user = $this->auth->currentUser($request->cookie('sessao'));
        if (! $user) return response()->json(['erro'=>'Faça login para continuar.'], 401);
        $role = $request->getHost() === config('cronos.admin_host') ? 'ADMIN' : 'USUARIO';
        if ($user['papel'] !== $role) return response()->json(['erro'=>'Acesso não permitido.'], 403);
        return $this->index();
    }

    public function index()
    {
        try {
            return response()->json($this->catalog->list());
        } catch (\Throwable $error) {
            report($error);
            return response()->json(['erro'=>'Catálogo temporariamente indisponível.'], 503);
        }
    }

    public function asset(Request $request, string $path)
    {
        try {
            $safe = Catalog::safePath($path);
            $body = $this->catalog->fetch($safe);
            if ($safe === 'catalog.json') {
                $decoded = json_decode($body, true, 32, JSON_THROW_ON_ERROR);
                $entries = is_array($decoded) ? ($decoded['payload']['editais'] ?? $decoded['editais'] ?? null) : null;
                if (! is_array($entries) || count($entries) < 1 || count($entries) > 500) {
                    throw new InvalidArgumentException('Catálogo premium inválido.');
                }
            }
            $extension = strtolower(pathinfo($safe, PATHINFO_EXTENSION));
            $mime = match ($extension) {
                'json'=>'application/json; charset=utf-8', 'png'=>'image/png',
                'jpg','jpeg'=>'image/jpeg',
            };
            return response($body, 200, ['Content-Type'=>$mime, 'X-Content-Type-Options'=>'nosniff',
                'Access-Control-Allow-Origin'=>'*', 'Cache-Control'=>'public, max-age='.($safe === 'catalog.json' ? '300' : '3600')]);
        } catch (InvalidArgumentException) {
            return response()->json(['erro'=>'Caminho inválido.'], 400);
        } catch (\Throwable $error) {
            report($error);
            return response()->json(['erro'=>'Catálogo temporariamente indisponível.'], 503);
        }
    }
}
