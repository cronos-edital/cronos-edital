<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\EssayCorrection;
use App\Services\LicenseIssuer;
use Illuminate\Http\Request;

class CorrectionController extends Controller
{
    public function __construct(private readonly EssayCorrection $correction, private readonly LicenseIssuer $licenses) {}

    public function availability()
    {
        return response()->json(['habilitada' => $this->correction->enabled(), 'limite' => $this->correction->limit()]);
    }

    public function correct(Request $request)
    {
        if (! $this->correction->enabled()) {
            return response()->json(['erro' => 'Correção por IA indisponível.'], 503);
        }
        $data = json_decode($request->getContent(), true, 8);
        $owner = $this->licenses->activeDevice(is_array($data) ? ($data['token'] ?? null) : null);
        if ($owner === null) {
            return response()->json(['erro' => 'Licença Premium ativa obrigatória.'], 403);
        }
        $fields = ['enunciado' => [10, 5000], 'resposta' => [50, 15000], 'criterios' => [0, 8000]];
        $text = [];
        foreach ($fields as $name => [$min, $max]) {
            $value = $data[$name] ?? '';
            $value = is_string($value) ? trim($value) : null;
            if ($value === null || mb_strlen($value) < $min || mb_strlen($value) > $max) {
                return response()->json(['erro' => "O campo $name deve ter entre $min e $max caracteres."], 400);
            }
            $text[$name] = $value;
        }
        [$status, $body] = $this->correction->correct($owner, $text['enunciado'], $text['resposta'], $text['criterios']);

        return response()->json($body, $status);
    }
}
