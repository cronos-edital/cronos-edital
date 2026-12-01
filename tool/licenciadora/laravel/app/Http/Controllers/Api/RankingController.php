<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\LicenseIssuer;
use App\Services\Ranking;
use Illuminate\Http\Request;
use InvalidArgumentException;

class RankingController extends Controller
{
    public function __construct(private readonly Ranking $ranking, private readonly LicenseIssuer $licenses) {}

    public function availability()
    {
        return response()->json(['habilitado' => $this->ranking->enabled()]);
    }

    /** O token só prova o Premium: não é gravado junto do ranking. */
    public function submit(Request $request)
    {
        return $this->run($request, function (array $data) {
            $this->ranking->submit($data['participante'] ?? null, $data['concurso'] ?? null,
                $data['apelido'] ?? null, $data['minutos'] ?? null, $data['acertos'] ?? null, $data['questoes'] ?? null);

            return $this->ranking->leaderboard($data['concurso'], $data['participante']);
        }, premium: true);
    }

    public function leaderboard(Request $request)
    {
        return $this->run($request, fn (array $data) => $this->ranking->leaderboard(
            $data['concurso'] ?? null, $data['participante'] ?? null), premium: true);
    }

    /** Sair não exige licença: o titular apaga os dados mesmo sem Premium. */
    public function forget(Request $request)
    {
        return $this->run($request, fn (array $data) => ['apagados' => $this->ranking->forget($data['participante'] ?? null)],
            premium: false);
    }

    private function run(Request $request, callable $action, bool $premium)
    {
        if (! $this->ranking->enabled()) {
            return response()->json(['erro' => 'Ranking indisponível.'], 503);
        }
        $data = json_decode($request->getContent(), true, 8);
        if (! is_array($data)) {
            return response()->json(['erro' => 'JSON inválido.'], 400);
        }
        if ($premium && $this->licenses->activeDevice($data['token'] ?? null) === null) {
            return response()->json(['erro' => 'Licença Premium ativa obrigatória.'], 403);
        }
        try {
            return response()->json($action($data));
        } catch (InvalidArgumentException $error) {
            return response()->json(['erro' => $error->getMessage()], 400);
        }
    }
}
