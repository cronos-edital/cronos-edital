<?php

namespace Tests\Feature;

use App\Services\Ranking;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class RankingTest extends TestCase
{
    use PremiumLicense;

    private const URL = 'https://api.tapiocageek.com.br/api/premium/ranking';

    private $migration;

    protected function setUp(): void
    {
        parent::setUp();
        $this->createLicense();
        $this->migration = require database_path('migrations/2026_12_01_000001_create_ranking_semanal.php');
        $this->migration->up();
        config(['cronos.ranking_enabled' => true]);
        $this->withoutMiddleware(\Illuminate\Routing\Middleware\ThrottleRequests::class);
    }

    protected function tearDown(): void
    {
        $this->migration->down();
        $this->dropLicense();
        parent::tearDown();
    }

    private function body(int $n = 1, array $over = []): array
    {
        return $over + ['token' => $this->token(), 'participante' => str_pad(dechex($n), 32, '0', STR_PAD_LEFT),
            'concurso' => 'trf-2026', 'apelido' => "Pessoa $n", 'minutos' => $n * 10, 'acertos' => 5, 'questoes' => 10];
    }

    public function test_it_is_off_by_default_or_without_the_table(): void
    {
        config(['cronos.ranking_enabled' => false]);
        $this->getJson(self::URL)->assertOk()->assertJson(['habilitado' => false]);
        $this->postJson(self::URL, $this->body())->assertStatus(503);
        config(['cronos.ranking_enabled' => true]);
        Schema::drop('ranking_semanal');
        $this->postJson(self::URL, $this->body())->assertStatus(503);
    }

    public function test_it_requires_premium_to_join_and_to_read(): void
    {
        $this->postJson(self::URL, $this->body(1, ['token' => 'x']))->assertForbidden();
        $this->postJson(self::URL.'/consulta', ['concurso' => 'trf-2026'])->assertForbidden();
        $this->assertSame(0, DB::table('ranking_semanal')->count());
    }

    public function test_positions_appear_only_with_ten_participants_and_no_identifier_leaks(): void
    {
        foreach (range(1, 9) as $n) {
            $this->postJson(self::URL, $this->body($n))->assertOk()->assertJson(['posicoes' => []]);
        }
        $response = $this->postJson(self::URL, $this->body(10))->assertOk()->assertJson(['participantes' => 10]);
        $response->assertJsonPath('posicoes.0.apelido', 'Pessoa 10')->assertJsonPath('minhaPosicao.posicao', 1);
        $this->assertStringNotContainsString(str_pad('a', 32, '0', STR_PAD_LEFT), $response->getContent());
        // O banco guarda só o hash do identificador.
        $this->assertFalse(DB::table('ranking_semanal')->where('participante', 'like', '000000%a')->exists());
        $this->postJson(self::URL, $this->body(10, ['minutos' => 1]))->assertJsonPath('minhaPosicao.posicao', 10);
        $this->assertSame(10, DB::table('ranking_semanal')->count());
    }

    public function test_it_rejects_forged_totals_and_personal_data_in_the_nickname(): void
    {
        foreach ([['minutos' => 6721], ['acertos' => 11], ['questoes' => 2001], ['minutos' => '10'],
            ['apelido' => 'eu@mail.com'], ['apelido' => '11999998888'], ['concurso' => '../x'], ['participante' => 'abc']] as $bad) {
            $this->postJson(self::URL, $this->body(1, $bad))->assertStatus(400);
        }
        $this->assertSame(0, DB::table('ranking_semanal')->count());
    }

    public function test_old_weeks_are_pruned_and_leaving_erases_everything_without_license(): void
    {
        DB::table('ranking_semanal')->insert(['participante' => str_repeat('f', 64), 'concurso' => 'trf-2026',
            'semana' => Ranking::week(Ranking::RETENTION_WEEKS), 'apelido' => 'Antigo', 'minutos' => 1, 'acertos' => 0, 'questoes' => 0]);
        $this->postJson(self::URL, $this->body(1))->assertOk();
        $this->postJson(self::URL, $this->body(1, ['concurso' => 'inss-2026']))->assertOk();
        $this->assertSame(2, DB::table('ranking_semanal')->count());
        DB::table('licencas')->update(['ativa' => false]);
        $this->postJson(self::URL.'/sair', ['participante' => $this->body(1)['participante']])
            ->assertOk()->assertJson(['apagados' => 2]);
        $this->assertSame(0, DB::table('ranking_semanal')->count());
    }
}
