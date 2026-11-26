<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class AdminContentTest extends TestCase
{
    private const HOST='https://admin.tapiocageek.com.br';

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
        Schema::create('leads_marketing', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('whatsapp');
            $t->string('origem'); $t->dateTime('criado_em');
        });
        Schema::create('editais', function (Blueprint $t) {
            $t->string('id')->primary(); $t->string('titulo'); $t->string('orgao');
            $t->string('banca'); $t->string('cargo'); $t->string('ano');
            $t->text('descricao'); $t->string('pasta'); $t->string('arquivo');
            $t->string('imagem'); $t->boolean('premium'); $t->string('salario');
            $t->text('materias'); $t->dateTime('criado_em');
        });
        DB::table('usuarios')->insert(['id'=>1,'nome'=>'Admin','email'=>'admin@example.com',
            'papel'=>'ADMIN','ativo'=>true]);
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256','admin-token'),'usuario_id'=>1,
            'expira_em'=>gmdate('Y-m-d H:i:s',time()+3600)]);
    }

    protected function tearDown(): void
    {
        foreach (['editais','leads_marketing','sessoes','usuarios'] as $table) Schema::dropIfExists($table);
        parent::tearDown();
    }

    private function request(string $method, string $url, ?array $data=null)
    {
        return $this->call($method,self::HOST.$url,[],['sessao'=>'admin-token'],[],
            ['CONTENT_TYPE'=>'application/json','HTTP_ACCEPT'=>'application/json'],
            $data===null ? '' : json_encode($data));
    }

    public function test_admin_leads_are_private_and_serialized(): void
    {
        DB::table('leads_marketing')->insert(['nome'=>'Pessoa','email'=>'p@example.com',
            'whatsapp'=>'11999998888','origem'=>'landing','criado_em'=>'2026-01-01 12:00:00']);
        $this->getJson(self::HOST.'/api/admin/leads')->assertUnauthorized();
        $this->request('GET','/api/admin/leads')->assertOk()
            ->assertJsonPath('0.email','p@example.com')
            ->assertJsonPath('0.criado_em','2026-01-01T12:00:00.000000Z');
        $this->getJson('https://api.tapiocageek.com.br/api/admin/leads')->assertNotFound();
    }

    public function test_editais_crud_rejects_unsafe_asset_paths(): void
    {
        $url='/api/admin/editais';
        $data=['titulo'=>'Edital Teste','orgao'=>'Órgão','banca'=>'Banca','cargo'=>'Cargo',
            'ano'=>'2026','descricao'=>'','pasta'=>'teste','arquivo'=>'teste/edital.json',
            'imagem'=>'teste/capa.png','premium'=>true,'salario'=>'','materias'=>''];
        $this->request('POST',$url,array_replace($data,['arquivo'=>'../secret.json']))->assertBadRequest();
        $created=$this->request('POST',$url,$data)->assertCreated()->assertJsonPath('titulo','Edital Teste');
        $id=$created->json('id');
        $this->request('GET',$url)->assertOk()->assertJsonPath('0.id',$id);
        $this->request('PUT',$url.'/'.$id,array_replace($data,['titulo'=>'Edital Atualizado']))
            ->assertOk()->assertJsonPath('titulo','Edital Atualizado');
        $this->request('DELETE',$url.'/'.$id)->assertOk()->assertExactJson(['ok'=>true]);
        $this->assertSame(0,DB::table('editais')->count());
    }

    public function test_admin_exports_leads_as_private_csv_without_formulas(): void
    {
        DB::table('leads_marketing')->insert(['nome'=>'=HYPERLINK("x")','email'=>'p@example.com',
            'whatsapp'=>'11999998888','origem'=>'a "b", c','criado_em'=>'2026-01-01 12:00:00']);
        $this->getJson(self::HOST.'/api/admin/leads.csv')->assertUnauthorized();
        $response=$this->request('GET','/api/admin/leads.csv')->assertOk()
            ->assertHeader('Content-Type','text/csv; charset=utf-8')
            ->assertHeader('Content-Disposition','attachment; filename="leads-marketing.csv"');
        $this->assertSame("nome,email,whatsapp,origem,criado_em\n"
            .'"\'=HYPERLINK(""x"")","p@example.com","11999998888","a ""b"", c","2026-01-01T12:00:00.000000Z"'."\n",
            $response->getContent());
    }
}
