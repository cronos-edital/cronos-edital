<?php

namespace Tests\Feature;

use App\Services\Catalog;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Schema;
use InvalidArgumentException;
use Tests\TestCase;

class CatalogTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('editais', function (Blueprint $t) {
            $t->string('id')->primary(); $t->string('titulo'); $t->string('cargo'); $t->string('orgao');
            $t->string('banca'); $t->string('ano'); $t->string('imagem'); $t->string('salario');
            $t->string('materias'); $t->boolean('premium');
        });
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('editais'); parent::tearDown();
    }

    public function test_external_catalog_wins_over_local_duplicate_and_public_api_lists_it(): void
    {
        $url = 'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json';
        Http::fake([$url => Http::response(['payload'=>['editais'=>[
            ['id'=>'external','arquivo'=>'orgao/edital.json',
                'descricao'=>'Órgão Externo - EDITAL 2026','imagem'=>'orgao/capa.png'],
        ]]], 200)]);
        DB::table('editais')->insert([
            ['id'=>'external','titulo'=>'Duplicata','cargo'=>'','orgao'=>'','banca'=>'','ano'=>'2026','imagem'=>'',
                'salario'=>'','materias'=>'','premium'=>true],
            ['id'=>'local','titulo'=>'Local','cargo'=>'Cargo','orgao'=>'Órgão','banca'=>'','ano'=>'2026',
                'imagem'=>'local/capa.png','salario'=>'','materias'=>'','premium'=>true],
        ]);
        $this->getJson('https://api.tapiocageek.com.br/api/editais-premium-gratis')->assertOk()
            ->assertJsonCount(2)->assertJsonFragment(['id'=>'external','titulo'=>'orgao'])
            ->assertJsonFragment(['id'=>'local','imagem'=>'/local/capa.png']);
        Http::assertSentCount(1);
    }

    public function test_catalog_asset_path_rejects_traversal_and_external_urls(): void
    {
        foreach (['../secret.json','%2e%2e/secret.json','https://evil.example/a.json',
            '//evil.example/a.json','file.txt','folder\\x.json'] as $bad) {
            try { Catalog::safePath($bad); $this->fail('Unsafe path accepted: '.$bad); }
            catch (InvalidArgumentException) { $this->assertTrue(true); }
        }
        $this->assertSame('orgao/edital.json', Catalog::safePath('orgao/edital.json'));
    }
}
