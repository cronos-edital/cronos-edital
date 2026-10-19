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
        $this->getJson('https://api.tapiocageek.com.br/api/admin/configuracoes')->assertNotFound();
    }
}
