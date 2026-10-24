<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class DeviceNotificationsTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) { $t->id(); $t->boolean('ativo'); });
        Schema::create('dispositivos', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->string('device_hash'); $t->boolean('liberado');
        });
        Schema::create('licencas', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->unsignedBigInteger('dispositivo_id');
            $t->text('codigo'); $t->boolean('ativa'); $t->dateTime('valido_ate');
        });
        Schema::create('notificacoes_editais', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('dispositivo_id'); $t->string('edital_id');
            $t->string('titulo'); $t->string('orgao'); $t->dateTime('criado_em'); $t->dateTime('lido_em')->nullable();
        });
        DB::table('usuarios')->insert([['id'=>1,'ativo'=>true], ['id'=>2,'ativo'=>true]]);
        DB::table('dispositivos')->insert([
            ['id'=>1,'usuario_id'=>1,'device_hash'=>'DEVICE-ONE','liberado'=>true],
            ['id'=>2,'usuario_id'=>2,'device_hash'=>'DEVICE-TWO','liberado'=>true],
        ]);
        DB::table('licencas')->insert(['usuario_id'=>1,'dispositivo_id'=>1,'codigo'=>'signed-token',
            'ativa'=>true,'valido_ate'=>gmdate('Y-m-d H:i:s', time()+3600)]);
        DB::table('notificacoes_editais')->insert([
            ['id'=>1,'dispositivo_id'=>1,'edital_id'=>'e1','titulo'=>'A','orgao'=>'X','criado_em'=>gmdate('Y-m-d H:i:s'),'lido_em'=>null],
            ['id'=>2,'dispositivo_id'=>2,'edital_id'=>'e2','titulo'=>'B','orgao'=>'Y','criado_em'=>gmdate('Y-m-d H:i:s'),'lido_em'=>null],
        ]);
    }

    protected function tearDown(): void
    {
        foreach (['notificacoes_editais','licencas','dispositivos','usuarios'] as $table) Schema::dropIfExists($table);
        parent::tearDown();
    }

    public function test_license_and_device_are_required_for_notifications(): void
    {
        $url='https://api.tapiocageek.com.br/api/dispositivo/notificacoes-editais';
        $this->getJson($url)->assertUnauthorized();
        $this->getJson($url, ['Authorization'=>'Bearer signed-token','X-Device-Code'=>'DEVICE-TWO'])->assertForbidden();
        $this->getJson($url, ['Authorization'=>'Bearer signed-token','X-Device-Code'=>'DEVICE-ONE'])
            ->assertOk()->assertJsonPath('unreadCount', 1)->assertJsonCount(1,'items');
    }

    public function test_mark_read_does_not_touch_foreign_device(): void
    {
        $url='https://api.tapiocageek.com.br/api/dispositivo/notificacoes-editais';
        $headers=['Authorization'=>'Bearer signed-token','X-Device-Code'=>'DEVICE-ONE'];
        $this->patchJson($url.'/2/lida', [], $headers)->assertNotFound();
        $this->patchJson($url.'/1/lida', [], $headers)->assertOk()->assertJsonPath('id', 1);
        $this->patchJson($url.'/1/lida', [], $headers)->assertOk();
        $this->getJson($url, $headers)->assertJsonPath('unreadCount', 0);
        $this->assertNull(DB::table('notificacoes_editais')->where('id', 2)->value('lido_em'));
    }
}
