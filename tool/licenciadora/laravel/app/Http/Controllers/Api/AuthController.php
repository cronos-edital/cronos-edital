<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\LegacyAuth;
use Illuminate\Http\Request;
use JsonException;

class AuthController extends Controller
{
    public function __construct(private readonly LegacyAuth $auth) {}

    public function login(Request $request)
    {
        try {
            $input = json_decode($request->getContent(), true, 32, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            return response()->json(['erro' => 'JSON inválido.'], 400);
        }
        if (! is_array($input) || ! is_string($input['email'] ?? null) || ! is_string($input['senha'] ?? null)) {
            return response()->json(['erro' => 'Dados inválidos.'], 400);
        }
        $user = $this->auth->authenticate($input['email'], $input['senha']);
        if ($user === null) return response()->json(['erro' => 'E-mail ou senha inválidos.'], 401);
        $role = $request->getHost() === config('cronos.admin_host') ? 'ADMIN' : 'USUARIO';
        if ($user['papel'] !== $role && ! ($role === 'ADMIN' && $user['papel'] === 'USUARIO')) {
            return response()->json(['erro' => 'Acesso não permitido.'], 403);
        }
        $hours = $this->auth->sessionDuration();
        $token = $this->auth->createSession($user['id'], $hours);
        return response()->json($user)->cookie('sessao', $token, $hours * 60, '/', null, true, true, false, 'strict');
    }

    public function me(Request $request)
    {
        $user = $this->auth->currentUser($request->cookie('sessao'));
        if ($request->getHost() === config('cronos.api_host') && $user && $user['papel'] !== 'USUARIO') {
            $user = null;
        }
        return response()->json($user ?? ['autenticado' => false]);
    }

    public function logout(Request $request)
    {
        $this->auth->logout($request->cookie('sessao'));
        return response()->json(['ok' => true])->cookie('sessao', '', -1, '/', null, true, true, false, 'strict');
    }
}
