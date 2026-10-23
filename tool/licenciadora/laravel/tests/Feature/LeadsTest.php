<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class LeadsTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('leads_marketing', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('whatsapp');
            $t->string('origem'); $t->dateTime('criado_em')->default('2026-01-01 00:00:00');
        });
    }

    protected function tearDown(): void
    {
        Schema::dropIfExists('leads_marketing'); parent::tearDown();
    }

    public function test_lead_validates_fields_and_is_saved_on_public_host(): void
    {
        $url='https://api.tapiocageek.com.br/api/leads';
        $this->postJson($url, ['nome'=>'','email'=>'bad','whatsapp'=>'123'])->assertBadRequest();
        $this->postJson($url, ['nome'=>'Pessoa', 'email'=>'p@example.com',
            'whatsapp'=>'(11) 99999-8888', 'origem'=>'landing'])->assertCreated()->assertExactJson(['ok'=>true]);
        $this->assertSame('11999998888', DB::table('leads_marketing')->value('whatsapp'));
        $this->postJson('https://admin.tapiocageek.com.br/api/leads', [])->assertNotFound();
    }
}
