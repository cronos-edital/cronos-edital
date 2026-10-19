<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;

class LegacyRequestPolicy
{
    public function handle(Request $request, Closure $next)
    {
        if (! in_array($request->method(), ['GET', 'HEAD', 'OPTIONS'], true)) {
            $origin = $request->header('Origin');
            if ($origin && $origin !== 'https://'.$request->getHost()) {
                return response()->json(['erro' => 'Origem não permitida.'], 403);
            }
            if (strlen($request->getContent()) > 65536) {
                return response()->json(['erro' => 'Requisição muito grande.'], 413);
            }
            if ($request->path() !== 'api/logout' && ! preg_match('~^api/dispositivo/notificacoes-editais/[1-9][0-9]*/lida$~D', $request->path())
                && ! str_starts_with(strtolower($request->header('Content-Type', '')), 'application/json')) {
                return response()->json(['erro' => 'Content-Type inválido.'], 400);
            }
        }
        return $next($request);
    }
}
