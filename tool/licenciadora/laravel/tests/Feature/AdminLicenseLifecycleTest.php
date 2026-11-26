<?php

namespace Tests\Feature;

use App\Services\LicenseIssuer;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class AdminLicenseLifecycleTest extends TestCase
{
    private const ADMIN = 'https://admin.tapiocageek.com.br/api/admin/usuarios';
    private const OLD_CODE = 'AAAAAAAAAAAAAAAAAAAAAA';
    private const NEW_CODE = 'BBBBBBBBBBBBBBBBBBBBBB';

    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->integer('plano_dias')->nullable(); $t->boolean('ativo')->default(true);
            $t->dateTime('criado_em')->default('2026-01-01 00:00:00');
        });
        Schema::create('dispositivos', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->string('device_hash')->unique();
            $t->boolean('liberado')->default(false); $t->dateTime('criado_em')->nullable();
        });
        Schema::create('licencas', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->unsignedBigInteger('dispositivo_id');
            $t->text('codigo'); $t->integer('plano_dias')->nullable(); $t->dateTime('emitido_em');
            $t->dateTime('valido_ate'); $t->boolean('ativa')->default(true);
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        DB::table('usuarios')->insert([
            ['id' => 1, 'nome' => 'Admin', 'email' => 'admin@example.com', 'papel' => 'ADMIN', 'plano_dias' => null],
            ['id' => 2, 'nome' => 'Pessoa', 'email' => 'p@example.com', 'papel' => 'USUARIO', 'plano_dias' => 30],
        ]);
        DB::table('sessoes')->insert(['token_hash' => hash('sha256', 'admin-token'), 'usuario_id' => 1,
            'expira_em' => gmdate('Y-m-d H:i:s', time() + 3600)]);

        $seed = str_repeat('s', SODIUM_CRYPTO_SIGN_SEEDBYTES);
        $public = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
        $this->app->bind(LicenseIssuer::class, fn () => new LicenseIssuer(
            strtr(base64_encode($seed), '+/', '-_'), strtr(base64_encode($public), '+/', '-_')));
    }

    protected function tearDown(): void
    {
        foreach (['sessoes', 'licencas', 'dispositivos', 'usuarios'] as $table) Schema::dropIfExists($table);
        parent::tearDown();
    }

    private function send(string $method, string $path, array $data = [])
    {
        return $this->call($method, self::ADMIN.$path, [], ['sessao' => 'admin-token'], [],
            ['CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json'],
            json_encode((object) $data));
    }

    private function device(): void
    {
        DB::table('dispositivos')->insert(['id' => 5, 'usuario_id' => 2, 'device_hash' => self::OLD_CODE]);
    }

    public function test_renew_replaces_the_active_license(): void
    {
        $this->device();
        $first = $this->send('POST', '/2/liberar')->assertOk()->json('codigo');
        DB::table('usuarios')->where('id', 2)->update(['plano_dias' => 365]);

        $second = $this->send('POST', '/2/renovar')->assertOk()
            ->assertJsonPath('products', ['premium_yearly'])->json('codigo');

        $this->assertNotSame($first, $second);
        $this->assertSame(2, DB::table('licencas')->count());
        $this->assertSame([$second], DB::table('licencas')->where('ativa', true)->pluck('codigo')->all());
    }

    public function test_renew_requires_a_previously_released_device(): void
    {
        $this->device();
        $this->send('POST', '/2/renovar')->assertConflict();
        $this->assertSame(0, DB::table('licencas')->count());
    }

    public function test_renew_requires_admin_session(): void
    {
        $this->postJson(self::ADMIN.'/2/renovar')->assertUnauthorized();
        $this->putJson(self::ADMIN.'/2/dispositivo', ['deviceCode' => self::NEW_CODE])->assertUnauthorized();
    }

    public function test_replacing_the_device_deactivates_the_license_and_allows_a_new_release(): void
    {
        $this->device();
        $this->send('POST', '/2/liberar')->assertOk();

        $this->send('PUT', '/2/dispositivo', ['deviceCode' => strtolower(self::NEW_CODE)])
            ->assertOk()->assertJsonPath('device_hash', self::NEW_CODE)->assertJsonPath('liberado', false);

        $this->assertSame(0, DB::table('licencas')->where('ativa', true)->count());
        $this->send('POST', '/2/liberar')->assertOk()->assertJsonPath('deviceCode', self::NEW_CODE);
    }

    public function test_replacing_the_device_rejects_invalid_or_foreign_codes(): void
    {
        $this->device();
        DB::table('dispositivos')->insert(['id' => 6, 'usuario_id' => 3, 'device_hash' => self::NEW_CODE]);

        $this->send('PUT', '/2/dispositivo', ['deviceCode' => 'curto'])->assertBadRequest();
        $this->send('PUT', '/2/dispositivo')->assertBadRequest();
        $this->send('PUT', '/2/dispositivo', ['deviceCode' => self::NEW_CODE])->assertConflict();
        $this->send('PUT', '/99/dispositivo', ['deviceCode' => 'CCCCCCCCCCCCCCCCCCCCCC'])->assertConflict();
        $this->assertSame(self::OLD_CODE, DB::table('dispositivos')->where('id', 5)->value('device_hash'));
    }

    public function test_replacing_with_the_same_code_keeps_the_license(): void
    {
        $this->device();
        $this->send('POST', '/2/liberar')->assertOk();
        $this->send('PUT', '/2/dispositivo', ['deviceCode' => self::OLD_CODE])->assertOk()
            ->assertJsonPath('liberado', true);
        $this->assertSame(1, DB::table('licencas')->where('ativa', true)->count());
    }
}
