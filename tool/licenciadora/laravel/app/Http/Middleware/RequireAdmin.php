<?php

namespace App\Http\Middleware;

use App\Services\LegacyAuth;
use Closure;
use Illuminate\Http\Request;

class RequireAdmin
{
    public function __construct(private readonly LegacyAuth $auth) {}

    public function handle(Request $request, Closure $next)
    {
        $user = $this->auth->currentUser($request->cookie('sessao'));
        if (! $user) return response()->json(['erro'=>'Faça login para continuar.'], 401);
        if ($user['papel'] !== 'ADMIN') return response()->json(['erro'=>'Acesso não permitido.'], 403);
        $request->attributes->set('cronos_admin', $user);
        return $next($request);
    }
}
