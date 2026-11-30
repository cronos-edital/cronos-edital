<?php

namespace Tests\Feature;

use App\Services\LegacyAuth;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class AccountDeletionTest extends TestCase
{
    private const URL = 'https://api.tapiocageek.com.br/api/minha-conta';
    private const TABLES = ['usuarios', 'dispositivos', 'licencas', 'notificacoes_editais', 'sessoes',
        'leads_marketing', 'uso_premium_gratuito'];

    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->string('senha_hash'); $t->string('senha_salt'); $t->integer('plano_dias')->nullable();
            $t->boolean('ativo')->default(true);
        });
        foreach (['dispositivos', 'licencas', 'notificacoes_editais'] as $table) {
            Schema::create($table, function (Blueprint $t) {
                $t->id(); $t->unsignedBigInteger('usuario_id'); $t->string('device_hash')->nullable();
            });
        }
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        Schema::create('leads_marketing', function (Blueprint $t) { $t->id(); $t->string('email'); });
        Schema::create('uso_premium_gratuito', function (Blueprint $t) { $t->id(); $t->string('device_code'); });

        foreach ([1 => 'USUARIO', 2 => 'USUARIO', 3 => 'ADMIN'] as $id => $role) {
            DB::table('usuarios')->insert(['id' => $id, 'nome' => "P$id", 'email' => "p$id@example.com",
                'papel' => $role, 'senha_salt' => 'sal', 'senha_hash' => LegacyAuth::passwordHash('senha-correta', 'sal')]);
            DB::table('dispositivos')->insert(['usuario_id' => $id, 'device_hash' => "D$id"]);
            DB::table('licencas')->insert(['usuario_id' => $id]);
            DB::table('notificacoes_editais')->insert(['usuario_id' => $id]);
            DB::table('sessoes')->insert(['token_hash' => hash('sha256', "t$id"), 'usuario_id' => $id,
                'expira_em' => gmdate('Y-m-d H:i:s', time() + 600)]);
            DB::table('leads_marketing')->insert(['email' => "P$id@Example.com"]);
            DB::table('uso_premium_gratuito')->insert(['device_code' => "D$id"]);
        }
    }

    protected function tearDown(): void
    {
        foreach (self::TABLES as $table) Schema::dropIfExists($table);
        parent::tearDown();
    }

    private function destroy(string $session, array $data)
    {
        return $this->call('DELETE', self::URL, [], ['sessao' => $session], [],
            ['CONTENT_TYPE' => 'application/json'], json_encode((object) $data));
    }

    public function test_subscriber_deletes_only_their_own_data(): void
    {
        $this->destroy('t1', ['senha' => 'senha-correta'])->assertOk();

        foreach (self::TABLES as $table) $this->assertSame(2, DB::table($table)->count(), $table);
        $this->assertSame([2, 3], DB::table('usuarios')->pluck('id')->map(fn ($id) => (int) $id)->all());
    }

    public function test_deletion_requires_session_password_and_subscriber_role(): void
    {
        $this->destroy('nenhuma', ['senha' => 'senha-correta'])->assertUnauthorized();
        $this->destroy('t3', ['senha' => 'senha-correta'])->assertForbidden();
        $this->destroy('t1', [])->assertBadRequest();
        for ($i = 0; $i < 4; ++$i) $this->destroy('t1', ['senha' => 'errada'])->assertBadRequest();
        $this->destroy('t1', ['senha' => 'senha-correta'])->assertTooManyRequests();
        foreach (self::TABLES as $table) $this->assertSame(3, DB::table($table)->count(), $table);
    }

    public function test_legal_pages_are_public_on_both_hosts(): void
    {
        foreach (['api', 'admin'] as $host) {
            foreach (['privacidade', 'termos', 'excluir-conta'] as $page) {
                $this->get("https://$host.tapiocageek.com.br/$page")->assertOk()
                    ->assertHeader('Content-Type', 'text/html; charset=utf-8');
            }
        }
    }
}
