<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class CandidateReviewTest extends TestCase
{
    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->boolean('ativo'); $t->integer('plano_dias')->nullable();
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        Schema::create('editais', function (Blueprint $t) {
            $t->string('id')->primary(); $t->string('titulo'); $t->string('orgao');
            $t->string('banca'); $t->string('cargo'); $t->string('ano'); $t->text('descricao');
            $t->string('pasta'); $t->string('arquivo'); $t->string('imagem'); $t->boolean('premium');
            $t->string('salario'); $t->text('materias'); $t->dateTime('criado_em');
        });
        Schema::create('editais_candidatos', function (Blueprint $t) {
            $t->id(); $t->string('status'); $t->string('cargo'); $t->string('salario');
            $t->string('link_fonte'); $t->dateTime('criado_em');
            $t->dateTime('revisado_em')->nullable(); $t->string('edital_id')->nullable();
        });
        DB::table('usuarios')->insert(['id'=>1,'nome'=>'Admin','email'=>'a@example.com','papel'=>'ADMIN','ativo'=>true]);
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256','token'),'usuario_id'=>1,
            'expira_em'=>gmdate('Y-m-d H:i:s', time()+3600)]);
        DB::table('editais_candidatos')->insert([
            ['id'=>1,'status'=>'pendente','cargo'=>'Cargo','salario'=>'R$ 3.000','link_fonte'=>'https://example.com',
                'criado_em'=>'2026-01-01 12:00:00'],
            ['id'=>2,'status'=>'pendente','cargo'=>'Outro','salario'=>'','link_fonte'=>'https://example.org',
                'criado_em'=>'2026-01-01 13:00:00'],
        ]);
    }

    protected function tearDown(): void
    {
        foreach (['editais_candidatos','editais','sessoes','usuarios'] as $t) Schema::dropIfExists($t);
        parent::tearDown();
    }

    private function callAdmin(string $method, string $path, array $data=[])
    {
        return $this->call($method,'https://admin.tapiocageek.com.br'.$path,[],['sessao'=>'token'],[],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json'],json_encode($data));
    }

    public function test_candidate_approval_is_transactional_and_not_repeatable(): void
    {
        $base='/api/admin/editais-candidatos';
        $this->getJson('https://admin.tapiocageek.com.br'.$base)->assertUnauthorized();
        $this->callAdmin('GET',$base)->assertOk()->assertJsonCount(2);
        $this->callAdmin('POST',$base.'/1/aprovar',['titulo'=>'Edital aprovado','orgao'=>'Órgão'])
            ->assertOk()->assertJsonPath('id','candidato-1');
        $this->assertSame('aprovado',DB::table('editais_candidatos')->where('id',1)->value('status'));
        $this->callAdmin('POST',$base.'/1/aprovar',['titulo'=>'Outro'])->assertStatus(409);
        $this->callAdmin('POST',$base.'/2/rejeitar')->assertOk()->assertExactJson(['ok'=>true]);
        $this->assertSame(1,DB::table('editais')->count());
    }
}
