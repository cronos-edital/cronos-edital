<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use InvalidArgumentException;

/**
 * Ranking por concurso (#38), conforme docs/licenciamento/ranking-privacidade.md.
 * Nenhuma coluna liga o participante à licença, à conta ou ao aparelho.
 */
class Ranking
{
    public const MIN_PARTICIPANTS = 10;
    public const RETENTION_WEEKS = 12;
    private const TABLE = 'ranking_semanal';

    public function enabled(): bool
    {
        return config('cronos.ranking_enabled') === true && Schema::hasTable(self::TABLE);
    }

    public static function week(int $weeksAgo = 0): string
    {
        return now('UTC')->subWeeks($weeksAgo)->format('o-\WW');
    }

    /** O banco guarda só o hash: quem lê a tabela não consegue apagar nem alterar em nome de alguém. */
    private function participant(mixed $id): string
    {
        if (! is_string($id) || ! preg_match('/^[a-f0-9]{32}$/D', $id)) {
            throw new InvalidArgumentException('Identificador de participante inválido.');
        }

        return hash('sha256', $id);
    }

    private function contest(mixed $id): string
    {
        if (! is_string($id) || ! preg_match('/^[a-z0-9][a-z0-9_-]{0,119}$/D', $id)) {
            throw new InvalidArgumentException('Concurso inválido.');
        }

        return $id;
    }

    public function submit(mixed $participant, mixed $contest, mixed $nickname, mixed $minutes, mixed $hits, mixed $questions): void
    {
        $participant = $this->participant($participant);
        $contest = $this->contest($contest);
        $nickname = is_string($nickname) ? trim(preg_replace('/\s+/u', ' ', $nickname) ?? '') : '';
        // Sem "@" nem sequência longa de dígitos: apelido não pode carregar e-mail ou telefone.
        if (! preg_match('/^[\p{L}\p{N} ._-]{3,24}$/uD', $nickname) || preg_match('/\d{6,}/', $nickname)) {
            throw new InvalidArgumentException('Apelido deve ter de 3 a 24 letras ou números.');
        }
        // Os números nascem no aparelho: os tetos limitam, mas não impedem, pontuação forjada.
        if (! is_int($minutes) || $minutes < 0 || $minutes > 6720
            || ! is_int($questions) || $questions < 0 || $questions > 2000
            || ! is_int($hits) || $hits < 0 || $hits > $questions) {
            throw new InvalidArgumentException('Métricas fora do limite semanal.');
        }
        DB::table(self::TABLE)->where('semana', '<', self::week(self::RETENTION_WEEKS - 1))->delete();
        DB::table(self::TABLE)->upsert([[
            'participante' => $participant, 'concurso' => $contest, 'semana' => self::week(),
            'apelido' => $nickname, 'minutos' => $minutes, 'acertos' => $hits, 'questoes' => $questions,
        ]], ['participante', 'concurso', 'semana'], ['apelido', 'minutos', 'acertos', 'questoes']);
    }

    public function leaderboard(mixed $contest, mixed $participant): array
    {
        $contest = $this->contest($contest);
        $me = $participant === null ? null : $this->participant($participant);
        $rows = DB::table(self::TABLE)->where('concurso', $contest)->where('semana', self::week())
            ->orderByDesc('minutos')->orderByDesc('acertos')->orderBy('participante')->get();
        $base = ['semana' => self::week(), 'participantes' => $rows->count(), 'minimo' => self::MIN_PARTICIPANTS,
            'posicoes' => [], 'minhaPosicao' => null];
        if ($rows->count() < self::MIN_PARTICIPANTS) {
            return $base;
        }
        foreach ($rows->values() as $index => $row) {
            $entry = ['posicao' => $index + 1, 'apelido' => $row->apelido, 'minutos' => (int) $row->minutos,
                'acertos' => (int) $row->acertos, 'questoes' => (int) $row->questoes,
                'voce' => $me !== null && hash_equals($me, $row->participante)];
            if ($index < 50) {
                $base['posicoes'][] = $entry;
            }
            if ($entry['voce']) {
                $base['minhaPosicao'] = $entry;
            }
        }

        return $base;
    }

    public function forget(mixed $participant): int
    {
        return DB::table(self::TABLE)->where('participante', $this->participant($participant))->delete();
    }
}
