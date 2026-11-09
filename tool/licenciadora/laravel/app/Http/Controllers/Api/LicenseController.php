<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\LegacyAuth;
use App\Services\LicenseIssuer;
use DomainException;
use Illuminate\Http\Request;
use InvalidArgumentException;
use JsonException;

class LicenseController extends Controller
{
    public function __construct(private readonly LegacyAuth $auth, private readonly LicenseIssuer $licenses) {}

    private function user(Request $request): ?array
    {
        return $this->auth->currentUser($request->cookie('sessao'));
    }

    public function show(Request $request)
    {
        $user = $this->user($request);
        if (! $user) return response()->json(['erro'=>'Faça login para continuar.'], 401);
        if ($user['papel'] !== 'USUARIO') return response()->json(['erro'=>'Acesso não permitido.'], 403);
        return response()->json($this->licenses->myLicense($user['id']));
    }

    /** Sem sessão: o próprio token assinado identifica a licença consultada. */
    public function status(Request $request)
    {
        try {
            $data = json_decode($request->getContent(), true, 8, JSON_THROW_ON_ERROR);
            if (! is_array($data) || ! is_string($data['token'] ?? null)) {
                return response()->json(['erro'=>'Informe o token.'], 400);
            }
            return response()->json(['status'=>$this->licenses->status($data['token'])]);
        } catch (JsonException|InvalidArgumentException) {
            return response()->json(['erro'=>'Token inválido.'], 400);
        }
    }

    public function register(Request $request)
    {
        $user = $this->user($request);
        if (! $user) return response()->json(['erro'=>'Faça login para continuar.'], 401);
        if ($user['papel'] !== 'USUARIO') return response()->json(['erro'=>'Acesso não permitido.'], 403);
        try {
            $data = json_decode($request->getContent(), true, 32, JSON_THROW_ON_ERROR);
            if (! is_array($data) || ! is_string($data['deviceCode'] ?? null)) {
                return response()->json(['erro'=>'Informe o deviceCode.'], 400);
            }
            [$status, $payload] = $this->licenses->register($user['id'], $data['deviceCode']);
            return response()->json($payload, $status);
        } catch (JsonException|InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()], 400);
        } catch (DomainException $error) {
            return response()->json(['erro'=>$error->getMessage()], 409);
        }
    }
}
