<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class AdminSettingsTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->boolean('ativo'); $t->integer('plano_dias')->nullable();
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        Schema::create('configuracoes_site', function (Blueprint $t) {
            $t->string('chave')->primary(); $t->string('valor');
        });
        DB::table('usuarios')->insert(['id'=>1,'nome'=>'Admin','email'=>'a@example.com',
            'papel'=>'ADMIN','ativo'=>true]);
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256','token'), 'usuario_id'=>1,
            'expira_em'=>gmdate('Y-m-d H:i:s',time()+3600)]);
    }

    protected function tearDown(): void
    {
        foreach (['configuracoes_site','sessoes','usuarios'] as $table) Schema::dropIfExists($table);
        parent::tearDown();
    }

    public function test_admin_settings_validation_and_persistence(): void
    {
        $url='https://admin.tapiocageek.com.br/api/admin/configuracoes';
        $this->getJson($url)->assertUnauthorized();
        $cookie=['sessao'=>'token'];
        $this->call('GET',$url,[],$cookie)->assertOk();
        $this->call('PUT',$url,[],$cookie,[],['CONTENT_TYPE'=>'application/json'],
            json_encode(['tempoSessaoHoras'=>0]))->assertBadRequest();
        $this->call('PUT',$url,[],$cookie,[],['CONTENT_TYPE'=>'application/json'],
            json_encode(['tempoSessaoHoras'=>24]))->assertOk()->assertJsonPath('tempoSessaoHoras',24);
        $this->assertSame('24', DB::table('configuracoes_site')->where('chave','tempo_sessao_horas')->value('valor'));
        // Toda opção oferecida pela API grava e volta (#52).
        foreach (['nomeSite','descricao','contatoEmail','whatsapp','rodape','aviso'] as $key) {
            $this->call('PUT',$url,[],$cookie,[],['CONTENT_TYPE'=>'application/json'],
                json_encode([$key=>"novo $key"]))->assertOk()->assertJsonPath($key,"novo $key");
        }
        $this->assertSame(['aviso','catalogoUrl','contatoEmail','descricao','nomeSite','rodape',
            'tempoSessaoHoras','whatsapp'], collect($this->call('GET',$url,[],$cookie)->json())->keys()->sort()->values()->all());
        // Clientes antigos ainda enviam as opções retiradas: são ignoradas.
        $this->call('PUT',$url,[],$cookie,[],['CONTENT_TYPE'=>'application/json'],
            json_encode(['manutencao'=>true,'planosAtivos'=>[30],'aviso'=>'ok']))
            ->assertOk()->assertJsonPath('aviso','ok')->assertJsonMissingPath('manutencao');
        $this->assertNull(DB::table('configuracoes_site')->where('chave','manutencao')->value('valor'));
        $this->call('PUT',$url,[],$cookie,[],['CONTENT_TYPE'=>'application/json'],
            json_encode(['outra'=>1]))->assertBadRequest();
        $this->getJson('https://api.tapiocageek.com.br/api/admin/configuracoes')->assertNotFound();
    }
}
