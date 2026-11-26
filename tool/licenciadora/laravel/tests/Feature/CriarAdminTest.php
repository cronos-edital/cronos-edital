<?php

namespace Tests\Feature;

use App\Services\LegacyAuth;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class CriarAdminTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email')->unique(); $t->string('senha_hash');
            $t->string('senha_salt'); $t->string('papel'); $t->integer('plano_dias')->nullable();
            $t->boolean('ativo')->default(true); $t->dateTime('criado_em');
        });
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('usuarios'); parent::tearDown();
    }

    public function test_creates_an_admin_that_can_authenticate(): void
    {
        $this->artisan('cronos:criar-admin', ['email' => 'Admin@Example.com'])
            ->expectsQuestion('Senha (mínimo 8 caracteres)', 'senha-segura')
            ->assertSuccessful();

        $user = (new LegacyAuth())->authenticate('admin@example.com', 'senha-segura');
        $this->assertSame('ADMIN', $user['papel']);
    }

    public function test_refuses_short_password_invalid_email_and_existing_account(): void
    {
        $this->artisan('cronos:criar-admin', ['email' => 'invalido'])->assertFailed();
        $this->artisan('cronos:criar-admin', ['email' => 'a@example.com'])
            ->expectsQuestion('Senha (mínimo 8 caracteres)', 'curta')->assertFailed();
        $this->assertSame(0, DB::table('usuarios')->count());

        $this->artisan('cronos:criar-admin', ['email' => 'a@example.com'])
            ->expectsQuestion('Senha (mínimo 8 caracteres)', 'senha-segura')->assertSuccessful();
        $this->artisan('cronos:criar-admin', ['email' => 'a@example.com'])->assertFailed();
        $this->assertSame(1, DB::table('usuarios')->count());
    }
}
