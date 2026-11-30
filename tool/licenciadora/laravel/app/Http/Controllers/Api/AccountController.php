<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\AccountDeletion;
use App\Services\LegacyAuth;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\RateLimiter;

class AccountController extends Controller
{
    public function destroy(Request $request, LegacyAuth $auth, AccountDeletion $deletion)
    {
        $user = $auth->currentUser($request->cookie('sessao'));
        if (! $user) return response()->json(['erro'=>'Faça login para continuar.'], 401);
        if ($user['papel'] !== 'USUARIO') return response()->json(['erro'=>'Acesso não permitido.'], 403);

        // Uma sessão aberta não basta: a senha é pedida de novo, com limite de erros.
        $key = 'excluir-conta:'.$user['id'];
        if (RateLimiter::tooManyAttempts($key, 5)) {
            return response()->json(['erro'=>'Muitas tentativas. Aguarde antes de tentar novamente.'], 429);
        }
        $data = json_decode($request->getContent(), true);
        $password = is_array($data) && is_string($data['senha'] ?? null) ? $data['senha'] : '';
        if ($password === '' || $auth->authenticate($user['email'], $password) === null) {
            RateLimiter::hit($key, 900);
            return response()->json(['erro'=>'Senha incorreta.'], 400);
        }
        $deletion->delete($user['id'], $user['email']);
        return response()->json(['ok'=>true])->cookie('sessao', '', -1, '/', null, true, true, false, 'strict');
    }
}
