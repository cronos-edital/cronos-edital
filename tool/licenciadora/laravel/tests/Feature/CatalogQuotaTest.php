<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class CatalogQuotaTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('uso_premium_gratuito', function (Blueprint $table) {
            $table->id(); $table->string('device_code'); $table->string('mes_referencia');
            $table->string('edital_id');
            $table->unique(['device_code', 'mes_referencia', 'edital_id'], 'uso_dispositivo_mes_edital');
        });
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('uso_premium_gratuito');
        parent::tearDown();
    }

    public function test_quota_grants_three_distinct_editais_and_replay_is_idempotent(): void
    {
        $url = 'https://api.tapiocageek.com.br/api/premium/cota';
        $this->getJson($url.'?deviceCode=phone-1')->assertOk()->assertJsonPath('restantes', 3);
        foreach (['a', 'b', 'c'] as $index => $id) {
            $this->postJson($url, ['deviceCode'=>'phone-1','editalId'=>$id])->assertOk()
                ->assertJsonPath('usados', $index + 1);
        }
        $this->postJson($url, ['deviceCode'=>'phone-1','editalId'=>'a'])->assertOk()
            ->assertJsonPath('restantes', 0);
        $this->postJson($url, ['deviceCode'=>'phone-1','editalId'=>'d'])->assertForbidden()
            ->assertJsonPath('permitido', false);
        $this->getJson($url.'?deviceCode=phone-1')->assertJsonPath('usados', 3);
        $this->getJson($url.'?deviceCode=phone-2')->assertJsonPath('usados', 0);
    }

    public function test_quota_rejects_bad_inputs_and_isolated_from_admin_host(): void
    {
        $url='https://api.tapiocageek.com.br/api/premium/cota';
        $this->getJson($url)->assertBadRequest();
        $this->postJson($url, ['deviceCode'=>' ','editalId'=>'a'])->assertBadRequest();
        $this->postJson($url, ['deviceCode'=>'phone','editalId'=>' '])->assertBadRequest();
        $this->postJson($url, ['deviceCode'=>str_repeat('x',256),'editalId'=>'a'])->assertBadRequest();
        $this->getJson('https://admin.tapiocageek.com.br/api/premium/cota?deviceCode=x')->assertNotFound();
    }
}
