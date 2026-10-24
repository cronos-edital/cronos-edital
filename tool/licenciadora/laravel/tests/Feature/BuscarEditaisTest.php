<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class BuscarEditaisTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('editais', function (Blueprint $t) {
            $t->string('id')->primary(); $t->string('titulo'); $t->string('cargo'); $t->string('orgao');
            $t->string('banca'); $t->string('ano'); $t->string('imagem'); $t->string('salario');
            $t->string('materias'); $t->boolean('premium');
        });
        Schema::create('editais_candidatos', function (Blueprint $t) {
            $t->id(); $t->text('titulo'); $t->text('resumo'); $t->string('link_fonte', 768)->unique();
            $t->text('fonte'); $t->text('publicado_em'); $t->string('status')->default('pendente');
            $t->string('edital_id')->nullable(); $t->dateTime('criado_em'); $t->dateTime('revisado_em')->nullable();
            $t->text('cargo'); $t->text('salario');
        });
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('editais_candidatos'); Schema::dropIfExists('editais');
        parent::tearDown();
    }

    public function test_buscar_editais_grava_candidatos_pendentes_de_cada_fonte(): void
    {
        Http::fake([
            'www.pciconcursos.com.br/*' => Http::response(
                '<div class="ca"><a href="/noticias/x">Concurso X</a>'
                .'<div class="cd">15 vagas até R$ 5.000,00AnalistaSuperior</div>'
                .'<div class="ce"><span>01/01/2027</span></div></div>',
                200,
            ),
            'folha.qconcursos.com/*' => Http::response(
                '<article><a href="/n/concurso-y">Concurso Y</a></article>', 200,
            ),
            'blog.grancursosonline.com.br/*' => Http::response(
                '<article><a href="/concurso-z/">Concurso Z aberto</a></article>', 200,
            ),
            'www.in.gov.br/*' => Http::response('<div class="sem-resultados"></div>', 200),
        ]);

        $this->artisan('editais:buscar')->assertSuccessful();

        $candidatos = DB::table('editais_candidatos')->orderBy('fonte')->get();
        $this->assertCount(3, $candidatos);
        $pciRow = $candidatos->firstWhere('fonte', 'pci_concursos');
        $this->assertSame('pendente', $pciRow->status);
        $this->assertSame('Analista', $pciRow->cargo);
        $this->assertSame('5.000,00', $pciRow->salario);
        $this->assertSame('https://www.pciconcursos.com.br/noticias/x', $pciRow->link_fonte);
        $this->assertNotEmpty($candidatos->firstWhere('fonte', 'folha_dirigida'));
        $this->assertNotEmpty($candidatos->firstWhere('fonte', 'gran_cursos'));
    }

    public function test_buscar_editais_e_idempotente_pelo_link(): void
    {
        Http::fake([
            'www.pciconcursos.com.br/*' => Http::response(
                '<div class="ca"><a href="/noticias/x">Concurso X</a></div>', 200,
            ),
            '*' => Http::response('<html></html>', 200),
        ]);

        $this->artisan('editais:buscar')->assertSuccessful();
        $this->artisan('editais:buscar')->assertSuccessful();

        $this->assertSame(1, DB::table('editais_candidatos')->count());
    }

    public function test_fonte_fora_do_ar_nao_derruba_as_demais(): void
    {
        Http::fake([
            'www.pciconcursos.com.br/*' => Http::response('', 503),
            'folha.qconcursos.com/*' => Http::response(
                '<article><a href="/n/concurso-y">Concurso Y</a></article>', 200,
            ),
            '*' => Http::response('<html></html>', 200),
        ]);

        $this->artisan('editais:buscar')->assertSuccessful();

        $this->assertSame(1, DB::table('editais_candidatos')->count());
        $this->assertSame('folha_dirigida', DB::table('editais_candidatos')->first()->fonte);
    }

    public function test_candidato_nunca_entra_direto_em_editais_sem_revisao(): void
    {
        Http::fake([
            'www.pciconcursos.com.br/*' => Http::response(
                '<div class="ca"><a href="/noticias/x">Concurso X</a></div>', 200,
            ),
            '*' => Http::response('<html></html>', 200),
        ]);

        $this->artisan('editais:buscar')->assertSuccessful();

        if (DB::table('editais_candidatos')->count() === 0) {
            $this->fail('Nenhum candidato foi gravado. Chamadas HTTP: '
                .json_encode(Http::recorded(fn ($req) => true)->map(fn ($r) => $r[0]->url())->all()));
        }
        $this->assertSame(0, DB::table('editais')->count());
        $this->assertSame('pendente', DB::table('editais_candidatos')->first()->status);
    }
}
