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
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->integer('plano_dias')->nullable(); $t->boolean('ativo');
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('sessoes'); Schema::dropIfExists('usuarios'); Schema::dropIfExists('editais'); parent::tearDown();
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

    public function test_mobile_catalog_paths_are_served_on_api_host(): void
    {
        Http::fake([
            'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json'
                => Http::response(['payload'=>['editais'=>[['id'=>'one','arquivo'=>'folder/edital.json']]]],200),
            'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/folder/edital.json'
                => Http::response('{"ok":true}',200),
        ]);
        $this->get('https://api.tapiocageek.com.br/catalog.json')->assertOk()
            ->assertHeader('Content-Type','application/json; charset=utf-8');
        $this->get('https://api.tapiocageek.com.br/folder/edital.json')->assertOk();
        $this->get('https://admin.tapiocageek.com.br/catalog.json')->assertNotFound();
    }

    public function test_my_premium_editais_requires_correct_role_and_session(): void
    {
        $url='https://api.tapiocageek.com.br/api/meus-editais-premium';
        $this->getJson($url)->assertUnauthorized();
        DB::table('usuarios')->insert(['id'=>1,'nome'=>'Pessoa','email'=>'p@example.com',
            'papel'=>'USUARIO','ativo'=>true]);
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256','test-token'),
            'usuario_id'=>1,'expira_em'=>gmdate('Y-m-d H:i:s',time()+3600)]);
        Http::fake(['https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json'
            => Http::response(['editais'=>[['id'=>'e1','arquivo'=>'folder/edital.json']]], 200)]);
        $this->call('GET', $url, [], ['sessao'=>'test-token'])
            ->assertOk()->assertJsonPath('0.id','e1');
        DB::table('usuarios')->where('id',1)->update(['papel'=>'ADMIN']);
        $this->call('GET', $url, [], ['sessao'=>'test-token'])->assertForbidden();
    }
}
