<?php

namespace App\Services;

/** Reconhece a banca organizadora citada no texto de uma notícia (#40). */
class BancaDetector
{
    /** Nome exibido => padrão. Siglas exigem maiúsculas para não casar palavra comum. */
    private const BANCAS = [
        'Cebraspe' => '/\b(?:(?i:cebraspe)|CESPE)\b/u',
        'FGV' => '/\b(?:FGV|(?i:funda[çc][ãa]o get[úu]lio vargas))\b/u',
        'FCC' => '/\b(?:FCC|(?i:funda[çc][ãa]o carlos chagas))\b/u',
        'Vunesp' => '/\b(?i:vunesp)\b/u',
        'Cesgranrio' => '/\b(?i:cesgranrio)\b/u',
        'IBFC' => '/\bIBFC\b/u',
        'Instituto AOCP' => '/\bAOCP\b/u',
        'Idecan' => '/\b(?i:idecan)\b/u',
        'Quadrix' => '/\b(?i:quadrix)\b/u',
        'Iades' => '/\b(?:IADES|Iades)\b/u',
        'Fundatec' => '/\b(?i:fundatec)\b/u',
        'Consulplan' => '/\b(?i:consulplan)\b/u',
        'Fepese' => '/\b(?:FEPESE|Fepese)\b/u',
        'Fadesp' => '/\b(?:FADESP|Fadesp)\b/u',
        'Ibade' => '/\b(?:IBADE|Ibade)\b/u',
        'Indepac' => '/\b(?:INDEPAC|Indepac)\b/u',
    ];

    /** Devolve vazio quando nenhuma ou mais de uma banca é citada. */
    public static function detect(string $text): string
    {
        $found = array_keys(array_filter(self::BANCAS,
            fn (string $pattern): bool => preg_match($pattern, $text) === 1));
        return count($found) === 1 ? $found[0] : '';
    }
}
