<?php

namespace Tests\Unit;

use App\Services\BancaDetector;
use PHPUnit\Framework\TestCase;

class BancaDetectorTest extends TestCase
{
    public function test_detects_a_single_known_board(): void
    {
        foreach ([
            'Banca CESPE divulga edital' => 'Cebraspe',
            'organizado pela Fundação Getúlio Vargas' => 'FGV',
            'inscrições na vunesp' => 'Vunesp',
            'provas do Instituto AOCP' => 'Instituto AOCP',
        ] as $text => $board) {
            $this->assertSame($board, BancaDetector::detect($text), $text);
        }
    }

    public function test_ambiguous_or_unknown_text_stays_empty(): void
    {
        foreach (['', 'edital com 20 vagas', 'FGV ou FCC podem organizar', 'a fcc em minúsculas', 'um cespe qualquer'] as $text) {
            $this->assertSame('', BancaDetector::detect($text), $text);
        }
    }
}
