<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class LegacyAuthTest extends TestCase
{
    private const API = 'https://api.tapiocageek.com.br';
    private const ADMIN = 'https://admin.tapiocageek.com.br';

    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $table) {
            $table->id(); $table->string('nome'); $table->string('email')->unique();
            $table->string('senha_hash'); $table->string('senha_salt');
            $table->string('papel'); $table->unsignedInteger('plano_dias')->nullable();
            $table->boolean('ativo')->default(true);
        });
        Schema::create('sessoes', function (Blueprint $table) {
            $table->string('token_hash')->primary(); $table->unsignedBigInteger('usuario_id');
            $table->dateTime('expira_em');
        });
        Schema::create('configuracoes_site', function (Blueprint $table) {
            $table->string('chave')->primary(); $table->string('valor');
        });
        DB::table('configuracoes_site')->insert(['chave' => 'tempo_sessao_horas', 'valor' => '12']);
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('configuracoes_site');
        Schema::dropIfExists('sessoes');
        Schema::dropIfExists('usuarios');
        parent::tearDown();
    }

    private function user(string $role = 'USUARIO', bool $active = true): void
    {
        $salt = 'dGVzdC1zYWx0';
        $value = $salt.':senha-correta';
        for ($i = 0; $i < 120000; ++$i) {
            $value = hash('sha256', $value, true);
        }
        DB::table('usuarios')->insert([
            'nome' => 'Pessoa', 'email' => 'teste@example.com',
            'senha_salt' => $salt, 'senha_hash' => strtr(base64_encode($value), '+/', '-_'),
            'papel' => $role, 'ativo' => $active,
        ]);
    }

    public function test_legacy_user_can_login_check_session_and_logout(): void
    {
        $this->user();
        $login = $this->postJson(self::API.'/api/login', ['email' => ' TESTE@example.com ', 'senha' => 'senha-correta'])
            ->assertOk()->assertJsonPath('papel', 'USUARIO');
        $cookie = collect($login->headers->getCookies())->first(fn ($cookie) => $cookie->getName() === 'sessao');
        $this->assertNotNull($cookie);
        $this->assertTrue($cookie->isHttpOnly());
        $this->assertTrue($cookie->isSecure());
        $this->assertSame('strict', strtolower($cookie->getSameSite()));
        $this->assertSame(hash('sha256', $cookie->getValue()), DB::table('sessoes')->value('token_hash'));
        $this->assertNotNull(app(\App\Services\LegacyAuth::class)->currentUser($cookie->getValue()));
        $this->call('GET', self::API.'/api/me', [], ['sessao' => $cookie->getValue()], [], ['HTTP_ACCEPT' => 'application/json'])
            ->assertOk()->assertJsonPath('email', 'teste@example.com');
        $this->call('POST', self::API.'/api/logout', [], ['sessao' => $cookie->getValue()], [],
            ['HTTP_ACCEPT' => 'application/json', 'CONTENT_TYPE' => 'application/json'], '{}')
            ->assertOk()->assertExactJson(['ok' => true]);
        $this->assertSame(0, DB::table('sessoes')->count());
        $this->call('GET', self::API.'/api/me', [], ['sessao' => $cookie->getValue()], [],
            ['HTTP_ACCEPT' => 'application/json'])
            ->assertExactJson(['autenticado' => false]);
    }

    public function test_wrong_role_and_inactive_user_are_denied(): void
    {
        $this->user('ADMIN');
        $this->postJson(self::API.'/api/login', ['email' => 'teste@example.com', 'senha' => 'senha-correta'])
            ->assertForbidden();
        $this->postJson(self::ADMIN.'/api/login', ['email' => 'teste@example.com', 'senha' => 'senha-correta'])
            ->assertOk();
        DB::table('usuarios')->update(['ativo' => false]);
        $this->postJson(self::ADMIN.'/api/login', ['email' => 'teste@example.com', 'senha' => 'senha-correta'])
            ->assertUnauthorized();
    }

    public function test_subscriber_can_use_panel_without_admin_permissions(): void
    {
        $this->user('USUARIO');
        $login=$this->postJson(self::ADMIN.'/api/login',
            ['email'=>'teste@example.com','senha'=>'senha-correta'])->assertOk();
        $cookie=collect($login->headers->getCookies())->first(fn ($c)=>$c->getName()==='sessao');
        $this->call('GET',self::ADMIN.'/api/me',[],['sessao'=>$cookie->getValue()])
            ->assertOk()->assertJsonPath('papel','USUARIO');
        $this->call('GET',self::ADMIN.'/api/admin/usuarios',[],['sessao'=>$cookie->getValue()])
            ->assertForbidden();
    }

    public function test_malformed_requests_and_foreign_origin_are_rejected(): void
    {
        $this->call('POST', self::API.'/api/login', [], [], [], ['CONTENT_TYPE' => 'application/json'], '{')
            ->assertStatus(400);
        $this->call('POST', self::API.'/api/login', [], [], [], ['CONTENT_TYPE' => 'text/plain'], '{}')
            ->assertStatus(400);
        $this->call('POST', self::API.'/api/login', [], [], [], ['CONTENT_TYPE' => 'application/json'], str_repeat('a', 65537))
            ->assertStatus(413);
        $this->postJson(self::ADMIN.'/api/login', [], ['Origin' => 'https://evil.example'])
            ->assertForbidden();
    }

    public function test_login_is_throttled_after_repeated_failures(): void
    {
        $this->user();
        $wrong = ['email' => 'teste@example.com', 'senha' => 'errada'];
        for ($i = 0; $i < 5; ++$i) {
            $this->postJson(self::API.'/api/login', $wrong)->assertUnauthorized();
        }
        $this->postJson(self::API.'/api/login', ['email' => ' TESTE@example.com ', 'senha' => 'senha-correta'])
            ->assertTooManyRequests()->assertHeader('Retry-After');
        $this->travel(61)->seconds();
        $this->postJson(self::API.'/api/login', ['email' => 'teste@example.com', 'senha' => 'senha-correta'])->assertOk();
    }

    public function test_login_is_throttled_per_account_across_addresses(): void
    {
        $this->user();
        for ($i = 0; $i < 100; ++$i) {
            $this->withServerVariables(['REMOTE_ADDR' => "10.0.0.$i"])
                ->postJson(self::API.'/api/login', ['email' => 'teste@example.com', 'senha' => 'errada'])
                ->assertUnauthorized();
        }
        $this->withServerVariables(['REMOTE_ADDR' => '10.0.1.1'])
            ->postJson(self::API.'/api/login', ['email' => 'teste@example.com', 'senha' => 'errada'])
            ->assertTooManyRequests();
    }

    public function test_a_single_address_cannot_lock_the_account_for_others(): void
    {
        $this->user();
        $wrong = ['email' => 'teste@example.com', 'senha' => 'errada'];
        for ($i = 0; $i < 150; ++$i) {
            if ($i % 5 === 0) $this->travel(61)->seconds();
            $this->withServerVariables(['REMOTE_ADDR' => '10.9.9.9'])->postJson(self::API.'/api/login', $wrong);
        }
        $this->withServerVariables(['REMOTE_ADDR' => '10.0.1.1'])
            ->postJson(self::API.'/api/login', ['email' => 'teste@example.com', 'senha' => 'senha-correta'])
            ->assertOk();
    }

    public function test_forwarded_address_is_ignored_unless_the_proxy_is_trusted(): void
    {
        $this->user();
        $wrong = ['email' => 'teste@example.com', 'senha' => 'errada'];
        $send = fn (string $client) => $this->withServerVariables(['REMOTE_ADDR' => '10.5.5.5'])
            ->postJson(self::API.'/api/login', $wrong, ['X-Forwarded-For' => $client]);
        for ($i = 0; $i < 5; ++$i) $send("203.0.113.$i")->assertUnauthorized();
        $send('203.0.113.99')->assertTooManyRequests();

        \Illuminate\Http\Middleware\TrustProxies::at(['10.5.5.5']);
        $send('203.0.113.100')->assertUnauthorized();
    }

    public function test_expired_session_is_rejected(): void
    {
        $this->user('ADMIN');
        DB::table('sessoes')->insert(['token_hash' => hash('sha256', 'vencida'), 'usuario_id' => 1,
            'expira_em' => gmdate('Y-m-d H:i:s', time() - 1)]);
        $this->call('GET', self::ADMIN.'/api/admin/usuarios', [], ['sessao' => 'vencida'])
            ->assertUnauthorized()->assertExactJson(['erro' => 'Faça login para continuar.']);
    }

    public function test_server_failure_does_not_expose_internal_details(): void
    {
        config(['app.debug' => false]);
        Schema::dropIfExists('usuarios');
        $response = $this->postJson(self::API.'/api/login', ['email' => 'teste@example.com', 'senha' => 'x'])
            ->assertStatus(500);
        foreach (['SQLSTATE', 'usuarios', '.php', 'trace'] as $detail) {
            $this->assertStringNotContainsString($detail, $response->getContent());
        }
    }
}
