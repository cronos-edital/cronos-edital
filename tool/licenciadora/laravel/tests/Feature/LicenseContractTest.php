<?php

namespace Tests\Feature;

use App\Services\LicenseIssuer;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class LicenseContractTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->boolean('ativo')->default(true); $t->integer('plano_dias')->nullable();
        });
        Schema::create('dispositivos', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id')->unique();
            $t->string('device_hash')->unique(); $t->boolean('liberado')->default(false);
            $t->dateTime('criado_em');
        });
        Schema::create('licencas', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->unsignedBigInteger('dispositivo_id');
            $t->text('codigo'); $t->integer('plano_dias')->nullable();
            $t->dateTime('emitido_em'); $t->dateTime('valido_ate'); $t->boolean('ativa')->default(true);
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        DB::table('usuarios')->insert(['id'=>1,'nome'=>'Teste','email'=>'teste@example.com','papel'=>'USUARIO','ativo'=>true,'plano_dias'=>30]);
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('sessoes'); Schema::dropIfExists('licencas'); Schema::dropIfExists('dispositivos'); Schema::dropIfExists('usuarios');
        parent::tearDown();
    }

    public function test_device_registration_and_signed_license_match_flutter_contract(): void
    {
        $seed = str_repeat("\x01", 32);
        $public = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
        $service = new LicenseIssuer(strtr(base64_encode($seed), '+/', '-_'), strtr(base64_encode($public), '+/', '-_'));
        $code = 'ABCDEFGHIJKLMNOPQRSTUV';
        $this->assertSame([201, ['deviceCode'=>$code, 'status'=>'pendente']], $service->register(1, $code));
        $this->assertSame([200, ['deviceCode'=>$code, 'status'=>'ja_registrado']], $service->register(1, $code));
        $license = $service->issue(1);
        [$payload64, $sig64] = explode('.', $license['codigo']);
        $payload = base64_decode(strtr($payload64, '-_', '+/'), true);
        $signature = base64_decode(strtr($sig64, '-_', '+/'), true);
        $this->assertTrue(sodium_crypto_sign_verify_detached($signature, $payload, $public));
        $this->assertSame($code, json_decode($payload, true)['deviceCode']);
        $this->assertSame(['premium_monthly'], $license['products']);
        $this->assertSame($license['codigo'], $service->myLicense(1)['codigo']);
        $this->expectException(\DomainException::class);
        $service->issue(1);
    }

    public function test_foreign_device_and_wrong_key_are_denied(): void
    {
        $seed = str_repeat("\x01", 32);
        $public = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
        $service = new LicenseIssuer(strtr(base64_encode($seed), '+/', '-_'), strtr(base64_encode($public), '+/', '-_'));
        $service->register(1, 'ABCDEFGHIJKLMNOPQRSTUV');
        DB::table('usuarios')->insert(['id'=>2,'nome'=>'Outro','email'=>'outro@example.com','papel'=>'USUARIO','ativo'=>true]);
        $this->assertSame(409, $service->register(2, 'ABCDEFGHIJKLMNOPQRSTUV')[0]);
        $wrong = new LicenseIssuer(strtr(base64_encode($seed), '+/', '-_'), strtr(base64_encode(str_repeat("\x02", 32)), '+/', '-_'));
        $this->expectException(\RuntimeException::class);
        $wrong->issue(1);
    }

    public function test_my_license_api_requires_user_session_and_registers_device(): void
    {
        $this->getJson('https://api.tapiocageek.com.br/api/minha-licenca')->assertUnauthorized();
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256', 'token-de-teste'),
            'usuario_id'=>1, 'expira_em'=>gmdate('Y-m-d H:i:s', time() + 3600)]);
        $cookie = ['sessao'=>'token-de-teste'];
        $url = 'https://api.tapiocageek.com.br/api/minha-licenca';
        $this->call('POST', $url, [], $cookie, [], ['CONTENT_TYPE'=>'application/json'],
            json_encode(['deviceCode'=>'ABCDEFGHIJKLMNOPQRSTUV']))
            ->assertStatus(201)->assertJsonPath('status', 'pendente');
        $this->call('GET', $url, [], $cookie)->assertOk()
            ->assertJsonPath('device_hash', 'ABCDEFGHIJKLMNOPQRSTUV');
        $this->call('GET', 'https://admin.tapiocageek.com.br/api/minha-licenca', [], $cookie)
            ->assertOk()->assertJsonPath('device_hash', 'ABCDEFGHIJKLMNOPQRSTUV');
        $this->call('POST', 'https://admin.tapiocageek.com.br/api/minha-licenca', [], $cookie, [],
            ['CONTENT_TYPE'=>'application/json'], json_encode(['deviceCode'=>'ABCDEFGHIJKLMNOPQRSTUV']))
            ->assertOk()->assertJsonPath('status','ja_registrado');
    }

    public function test_license_status_reports_revocation_and_expiry_without_session(): void
    {
        $seed = str_repeat("\x01", 32);
        $public = sodium_crypto_sign_publickey(sodium_crypto_sign_seed_keypair($seed));
        $service = new LicenseIssuer(strtr(base64_encode($seed), '+/', '-_'), strtr(base64_encode($public), '+/', '-_'));
        $service->register(1, 'ABCDEFGHIJKLMNOPQRSTUV');
        $token = $service->issue(1)['codigo'];
        $status = fn (string $value, string $host = 'api') => $this->call('POST',
            "https://$host.tapiocageek.com.br/api/licenca/status", [], [], [],
            ['CONTENT_TYPE'=>'application/json'], json_encode(['token'=>$value]));

        $status($token)->assertOk()->assertExactJson(['status'=>'ativa']);

        DB::table('licencas')->update(['ativa'=>false]);
        $status($token)->assertOk()->assertExactJson(['status'=>'revogada']);
        DB::table('licencas')->update(['ativa'=>true]);

        DB::table('usuarios')->where('id', 1)->update(['ativo'=>false]);
        $status($token)->assertOk()->assertExactJson(['status'=>'revogada']);
        DB::table('usuarios')->where('id', 1)->update(['ativo'=>true]);

        // Renovação: o mesmo aparelho recebe o código novo no lugar do antigo.
        $renewed = $service->issue(1, true)['codigo'];
        $status($token)->assertOk()->assertExactJson(['status'=>'substituida', 'codigo'=>$renewed]);
        $status($renewed)->assertOk()->assertExactJson(['status'=>'ativa']);

        // Troca de aparelho: os códigos do aparelho antigo ficam revogados.
        $service->replaceDevice(1, 'ZZZZZZZZZZZZZZZZZZZZZZ');
        $status($token)->assertOk()->assertExactJson(['status'=>'revogada']);
        $status($renewed)->assertOk()->assertExactJson(['status'=>'revogada']);
        $service->issue(1);
        $status($renewed)->assertOk()->assertExactJson(['status'=>'revogada']);
        $token = DB::table('licencas')->where('ativa', true)->value('codigo');

        DB::table('licencas')->update(['valido_ate'=>gmdate('Y-m-d H:i:s', time() - 60)]);
        $status($token)->assertOk()->assertExactJson(['status'=>'expirada']);

        [$payload] = explode('.', $token);
        $status($payload.'.QUJD')->assertOk()->assertExactJson(['status'=>'desconhecida']);
        $status('nao-e-token')->assertStatus(400);
        $status($token, 'admin')->assertNotFound();
    }
}
