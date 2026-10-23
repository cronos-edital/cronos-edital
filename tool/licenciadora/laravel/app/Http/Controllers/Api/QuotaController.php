<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\FreeQuota;
use Illuminate\Http\Request;
use JsonException;
use RuntimeException;

class QuotaController extends Controller
{
    public function __construct(private readonly FreeQuota $quota) {}

    private function validCode(mixed $code): ?string
    {
        return is_string($code) && trim($code) !== '' && strlen($code) <= 255 ? trim($code) : null;
    }

    public function status(Request $request)
    {
        $code = $this->validCode($request->query('deviceCode'));
        if ($code === null) return response()->json(['erro'=>'Informe o deviceCode.'], 400);
        return response()->json($this->quota->status($code));
    }

    public function consume(Request $request)
    {
        try {
            $data = json_decode($request->getContent(), true, 32, JSON_THROW_ON_ERROR);
        } catch (JsonException) {
            return response()->json(['erro'=>'JSON inválido.'], 400);
        }
        $code = $this->validCode(is_array($data) ? ($data['deviceCode'] ?? null) : null);
        $editalId = $this->validCode(is_array($data) ? ($data['editalId'] ?? null) : null);
        if ($code === null) return response()->json(['erro'=>'Informe o deviceCode.'], 400);
        if ($editalId === null) return response()->json(['erro'=>'Informe o editalId.'], 400);
        try {
            [$status, $payload] = $this->quota->consume($code, $editalId);
            return response()->json($payload, $status);
        } catch (RuntimeException) {
            return response()->json(['erro'=>'Cota temporariamente indisponível.'], 503);
        }
    }
}
