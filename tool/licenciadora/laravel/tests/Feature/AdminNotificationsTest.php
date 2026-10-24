<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class AdminNotificationsTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->integer('plano_dias')->nullable(); $t->boolean('ativo');
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        Schema::create('dispositivos', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->string('device_hash'); $t->boolean('liberado');
        });
        Schema::create('licencas', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->unsignedBigInteger('dispositivo_id');
            $t->text('codigo'); $t->boolean('ativa'); $t->dateTime('valido_ate');
        });
        Schema::create('editais', function (Blueprint $t) {
            $t->string('id')->primary(); $t->string('titulo'); $t->string('orgao'); $t->boolean('premium');
        });
        Schema::create('notificacoes_editais', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->unsignedBigInteger('dispositivo_id');
            $t->string('edital_id'); $t->string('titulo'); $t->string('orgao');
            $t->dateTime('criado_em')->default('2026-01-01 00:00:00'); $t->dateTime('lido_em')->nullable();
        });
        DB::table('usuarios')->insert([
            ['id'=>1,'nome'=>'Admin','email'=>'admin@example.com','papel'=>'ADMIN','ativo'=>true],
            ['id'=>2,'nome'=>'Pessoa','email'=>'p@example.com','papel'=>'USUARIO','ativo'=>true],
        ]);
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256','admin-token'),'usuario_id'=>1,
            'expira_em'=>gmdate('Y-m-d H:i:s',time()+3600)]);
        DB::table('dispositivos')->insert(['id'=>1,'usuario_id'=>2,'device_hash'=>'DEVICE','liberado'=>true]);
        DB::table('licencas')->insert(['usuario_id'=>2,'dispositivo_id'=>1,'codigo'=>'signed',
            'ativa'=>true,'valido_ate'=>gmdate('Y-m-d H:i:s',time()+3600)]);
        DB::table('editais')->insert(['id'=>'edital-1','titulo'=>'Edital A','orgao'=>'Órgão','premium'=>true]);
    }

    protected function tearDown(): void
    {
        foreach (['notificacoes_editais','editais','licencas','dispositivos','sessoes','usuarios'] as $table)
            Schema::dropIfExists($table);
        parent::tearDown();
    }

    public function test_admin_notification_requires_role_and_eligible_device(): void
    {
        $url='https://admin.tapiocageek.com.br/api/admin/usuarios/2/notificacoes-editais';
        $this->postJson($url,['editalId'=>'edital-1'])->assertUnauthorized();
        $this->call('POST',$url,[],['sessao'=>'admin-token'],[],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json'],
            json_encode(['editalId'=>'edital-1']))->assertCreated()->assertJsonPath('titulo','Edital A');
        $this->assertSame(1,DB::table('notificacoes_editais')->count());
        DB::table('dispositivos')->where('id',1)->update(['liberado'=>false]);
        $this->call('POST',$url,[],['sessao'=>'admin-token'],[],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json'],
            json_encode(['editalId'=>'edital-1']))->assertStatus(409);
        $this->postJson('https://api.tapiocageek.com.br/api/admin/usuarios/2/notificacoes-editais',
            ['editalId'=>'edital-1'])->assertNotFound();
    }
}
