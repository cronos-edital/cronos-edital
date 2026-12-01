<?php

namespace Tests\Feature;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class CorrectionTest extends TestCase
{
    use PremiumLicense;

    private const URL = 'https://api.tapiocageek.com.br/api/premium/correcao';

    protected function setUp(): void
    {
        parent::setUp();
        $this->createLicense();
        config(['cache.default' => 'array', 'cronos.correction.enabled' => true,
            'cronos.correction.api_key' => 'chave-de-teste', 'cronos.correction.monthly_limit' => 2,
            'cronos.correction.model' => 'claude-opus-5-5']);
        Cache::flush();
        Http::preventStrayRequests();
    }

    protected function tearDown(): void
    {
        $this->dropLicense();
        parent::tearDown();
    }

    private function body(array $over = []): array
    {
        return $over + ['token' => $this->token(), 'enunciado' => 'Explique o princípio da legalidade.',
            'resposta' => str_repeat('A administração só age conforme a lei. ', 3)];
    }

    private function fakeModel(string $stop = 'end_turn', float $grade = 7.25): void
    {
        Http::fake(['api.anthropic.com/*' => Http::response(['stop_reason' => $stop, 'content' => [
            ['type' => 'thinking', 'thinking' => ''],
            ['type' => 'text', 'text' => json_encode(['nota' => $grade, 'resumo' => 'Bom.',
                'pontos_fortes' => ['Clareza'], 'melhorias' => ['Citar a Constituição']])],
        ]])]);
    }

    public function test_it_is_off_without_flag_or_key(): void
    {
        config(['cronos.correction.api_key' => '']);
        $this->getJson(self::URL)->assertOk()->assertJson(['habilitada' => false]);
        $this->postJson(self::URL, $this->body())->assertStatus(503);
        Http::assertNothingSent();
    }

    public function test_it_requires_an_active_license(): void
    {
        $this->postJson(self::URL, $this->body(['token' => $this->token('ZZZZZZZZZZZZZZZZZZZZZZ')]))->assertForbidden();
        DB::table('licencas')->update(['ativa' => false]);
        $this->postJson(self::URL, $this->body())->assertForbidden();
        Http::assertNothingSent();
    }

    public function test_it_returns_the_estimate_with_the_notice_and_counts_the_quota(): void
    {
        $this->fakeModel(grade: 14);
        $this->postJson(self::URL, $this->body())->assertOk()
            ->assertJson(['nota' => 10, 'pontosFortes' => ['Clareza'], 'restantes' => 1])
            ->assertJsonPath('aviso', 'Estimativa gerada por IA. Não substitui a correção oficial da banca.');
        Http::assertSent(fn ($request) => $request->hasHeader('x-api-key', 'chave-de-teste')
            && $request['model'] === 'claude-opus-5-5' && $request['fallbacks'] === 'default'
            && ! str_contains($request->body(), $this->token()));
        $this->postJson(self::URL, $this->body())->assertOk()->assertJson(['restantes' => 0]);
        $this->postJson(self::URL, $this->body())->assertStatus(429);
        Http::assertSentCount(2);
    }

    public function test_failures_and_refusals_do_not_consume_the_quota(): void
    {
        Http::fakeSequence()->push([], 529)->push(['stop_reason' => 'refusal', 'content' => []])
            ->push(['stop_reason' => 'max_tokens', 'content' => []]);
        $this->postJson(self::URL, $this->body())->assertStatus(502);
        $this->postJson(self::URL, $this->body())->assertStatus(422);
        $this->postJson(self::URL, $this->body())->assertStatus(502);
        $this->fakeModel();
        $this->assertSame(2, app(\App\Services\EssayCorrection::class)->remaining('ABCDEFGHIJKLMNOPQRSTUV'));
    }

    public function test_it_validates_sizes_before_calling_the_model(): void
    {
        $this->postJson(self::URL, $this->body(['resposta' => 'curta']))->assertStatus(400);
        $this->postJson(self::URL, $this->body(['enunciado' => str_repeat('a', 5001)]))->assertStatus(400);
        $this->postJson(self::URL, $this->body(['criterios' => ['lista']]))->assertStatus(400);
        Http::assertNothingSent();
    }
}
