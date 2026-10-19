<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class AdminUsersTest extends TestCase
{
    private const ADMIN = 'https://admin.tapiocageek.com.br/api/admin/usuarios';

    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email')->unique();
            $t->string('senha_hash'); $t->string('senha_salt'); $t->string('papel');
            $t->integer('plano_dias')->nullable(); $t->boolean('ativo')->default(true);
            $t->dateTime('criado_em')->default('2026-01-01 00:00:00');
        });
        Schema::create('dispositivos', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->string('device_hash'); $t->boolean('liberado');
        });
        Schema::create('licencas', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('valido_ate'); $t->boolean('ativa');
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        DB::table('usuarios')->insert(['id'=>1,'nome'=>'Admin','email'=>'admin@example.com',
            'senha_hash'=>'hash','senha_salt'=>'salt','papel'=>'ADMIN','ativo'=>true]);
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256','admin-token'),'usuario_id'=>1,
            'expira_em'=>gmdate('Y-m-d H:i:s', time()+3600)]);
    }

    protected function tearDown(): void
    {
        foreach (['sessoes','licencas','dispositivos','usuarios'] as $table) Schema::dropIfExists($table);
        parent::tearDown();
    }

    public function test_admin_user_crud_and_host_isolation(): void
    {
        $this->getJson(self::ADMIN)->assertUnauthorized();
        $this->getJson('https://api.tapiocageek.com.br/api/admin/usuarios')->assertNotFound();
        $cookie=['sessao'=>'admin-token'];
        $this->call('GET', self::ADMIN, [], $cookie)->assertOk()->assertExactJson([]);
        $created=$this->call('POST', self::ADMIN, [], $cookie, [],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json'],
            json_encode(['nome'=>'Pessoa','email'=>'PESSOA@example.com','senha'=>'senha-segura',
                'planoDias'=>30]))->assertCreated()->assertJsonPath('email','pessoa@example.com');
        $id=$created->json('id');
        $this->assertSame('USUARIO', DB::table('usuarios')->where('id',$id)->value('papel'));
        $this->call('PUT', self::ADMIN.'/'.$id, [], $cookie, [],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json'],
            json_encode(['ativo'=>false]))->assertOk()->assertJsonPath('ativo', false);
        $this->call('POST', self::ADMIN, [], $cookie, [],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json','HTTP_ORIGIN'=>'https://evil.example'],
            '{}')->assertForbidden();
    }

    public function test_admin_role_cannot_be_escalated_through_user_edit(): void
    {
        DB::table('usuarios')->insert(['id'=>2,'nome'=>'Pessoa','email'=>'p@example.com',
            'senha_hash'=>'hash','senha_salt'=>'salt','papel'=>'USUARIO','ativo'=>true]);
        $cookie=['sessao'=>'admin-token'];
        $this->call('PUT', self::ADMIN.'/2', [], $cookie, [],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json'],
            json_encode(['papel'=>'ADMIN','nome'=>'Mudou']))->assertBadRequest();
        $this->assertSame('USUARIO', DB::table('usuarios')->where('id',2)->value('papel'));
    }
}
