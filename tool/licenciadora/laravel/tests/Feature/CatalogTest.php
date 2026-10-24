<?php

namespace Tests\Feature;

use App\Services\Catalog;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use InvalidArgumentException;
use RuntimeException;
use Tests\TestCase;

class CatalogTest extends TestCase
{
    private string $dir;

    protected function setUp(): void
    {
        parent::setUp();
        Schema::create('editais', function (Blueprint $t) {
            $t->string('id')->primary(); $t->string('titulo'); $t->string('cargo'); $t->string('orgao');
            $t->string('banca'); $t->string('ano'); $t->string('imagem'); $t->string('salario');
            $t->string('materias'); $t->boolean('premium');
        });
        Schema::create('usuarios', function (Blueprint $t) {
            $t->id(); $t->string('nome'); $t->string('email'); $t->string('papel');
            $t->integer('plano_dias')->nullable(); $t->boolean('ativo');
        });
        Schema::create('sessoes', function (Blueprint $t) {
            $t->string('token_hash')->primary(); $t->unsignedBigInteger('usuario_id'); $t->dateTime('expira_em');
        });
        $this->dir = sys_get_temp_dir().'/cronos-catalog-'.bin2hex(random_bytes(6));
        mkdir($this->dir);
        mkdir($this->dir.'/arquivos');
        config(['cronos.catalog_dir' => $this->dir]);
    }

    protected function tearDown(): void
    {
        foreach (glob($this->dir.'/arquivos/*') ?: [] as $f) {
            unlink($f);
        }
        if (is_file($this->dir.'/catalog.json')) {
            unlink($this->dir.'/catalog.json');
        }
        rmdir($this->dir.'/arquivos');
        rmdir($this->dir);
        Schema::dropIfExists('sessoes'); Schema::dropIfExists('usuarios'); Schema::dropIfExists('editais');
        parent::tearDown();
    }

    private function canonical(mixed $value): string
    {
        if (is_array($value)) {
            if (array_is_list($value)) {
                return '['.implode(',', array_map($this->canonical(...), $value)).']';
            }
            ksort($value, SORT_STRING);
            $pairs = [];
            foreach ($value as $k => $v) {
                $pairs[] = json_encode((string) $k, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES).':'.$this->canonical($v);
            }
            return '{'.implode(',', $pairs).'}';
        }
        return json_encode($value, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    }

    /** @param array<int,array<string,mixed>> $editais */
    private function publish(array $editais): void
    {
        $pair = sodium_crypto_sign_keypair();
        $secret = sodium_crypto_sign_secretkey($pair);
        config(['cronos.catalog_public_key' => base64_encode(sodium_crypto_sign_publickey($pair))]);
        $payload = ['version' => 1, 'editais' => $editais];
        $signature = sodium_crypto_sign_detached($this->canonical($payload), $secret);
        $envelope = ['version' => 1, 'payload' => $payload,
            'signature' => rtrim(strtr(base64_encode($signature), '+/', '-_'), '=')];
        file_put_contents($this->dir.'/catalog.json', json_encode($envelope, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES));
    }

    public function test_signed_catalog_wins_over_local_duplicate_and_public_api_lists_it(): void
    {
        $this->publish([
            ['id' => 'external', 'titulo' => 'Órgão Externo', 'estado' => 'pendente'],
        ]);
        DB::table('editais')->insert([
            ['id'=>'external','titulo'=>'Duplicata','cargo'=>'','orgao'=>'','banca'=>'','ano'=>'2026','imagem'=>'',
                'salario'=>'','materias'=>'','premium'=>true],
            ['id'=>'local','titulo'=>'Local','cargo'=>'Cargo','orgao'=>'Órgão','banca'=>'','ano'=>'2026',
                'imagem'=>'local/capa.png','salario'=>'','materias'=>'','premium'=>true],
        ]);
        $this->getJson('https://api.tapiocageek.com.br/api/editais-premium-gratis')->assertOk()
            ->assertJsonCount(2)
            ->assertJsonFragment(['id'=>'external','titulo'=>'Órgão Externo','estado'=>'pendente','catalogoAssinado'=>true])
            ->assertJsonFragment(['id'=>'local','imagem'=>'/local/capa.png','estado'=>'legado','catalogoAssinado'=>false]);
    }

    public function test_catalog_asset_path_rejects_traversal_and_external_urls(): void
    {
        foreach (['../secret.json', '%2e%2e/secret.json', 'https://evil.example/a.json',
            '//evil.example/a.json', 'file.txt', 'folder\\x.json'] as $bad) {
            try {
                Catalog::safePath($bad);
                $this->fail('Unsafe path accepted: '.$bad);
            } catch (InvalidArgumentException) {
                $this->assertTrue(true);
            }
        }
        $hash = str_repeat('a', 64);
        $this->assertSame("arquivos/$hash.json", Catalog::safePath("arquivos/$hash.json"));
    }

    public function test_mobile_catalog_paths_are_served_on_api_host(): void
    {
        $bytes = json_encode(['titulo' => 'Edital real']);
        $hash = hash('sha256', $bytes);
        file_put_contents($this->dir.'/arquivos/'.$hash.'.json', $bytes);
        $this->publish([
            ['id' => 'one', 'titulo' => 'Edital Um', 'estado' => 'disponivel',
                'arquivo' => "arquivos/$hash.json", 'sha256' => $hash, 'tamanhoBytes' => strlen($bytes)],
        ]);
        $this->get('https://api.tapiocageek.com.br/catalog.json')->assertOk()
            ->assertHeader('Content-Type', 'application/json; charset=utf-8');
        $this->get("https://api.tapiocageek.com.br/arquivos/$hash.json")->assertOk();
        $this->get('https://admin.tapiocageek.com.br/catalog.json')->assertNotFound();
    }

    public function test_catalog_never_fetches_remote_origin(): void
    {
        $this->publish([['id' => 'x', 'estado' => 'pendente']]);
        $reflection = new \ReflectionClass(Catalog::class);
        $this->assertFalse($reflection->hasConstant('ORIGIN'), 'Catalog não deve mais ter origem remota fixa.');
        $source = app(Catalog::class)->source();
        $this->assertSame(1, $source['version']);
    }

    public function test_catalog_rejects_tampered_signature(): void
    {
        $this->publish([['id' => 'x', 'estado' => 'pendente']]);
        $raw = json_decode(file_get_contents($this->dir.'/catalog.json'), true);
        $raw['payload']['editais'][0]['id'] = 'fraude';
        file_put_contents($this->dir.'/catalog.json', json_encode($raw));
        $this->expectException(InvalidArgumentException::class);
        app(Catalog::class)->source();
    }

    public function test_catalog_rejects_asset_not_matching_manifest(): void
    {
        $bytes = 'conteudo original';
        $hash = hash('sha256', $bytes);
        file_put_contents($this->dir.'/arquivos/'.$hash.'.json', $bytes);
        $this->publish([
            ['id' => 'x', 'estado' => 'disponivel', 'arquivo' => "arquivos/$hash.json",
                'sha256' => $hash, 'tamanhoBytes' => strlen($bytes)],
        ]);
        file_put_contents($this->dir.'/arquivos/'.$hash.'.json', 'conteudo adulterado!!');
        $this->expectException(RuntimeException::class);
        app(Catalog::class)->fetch("arquivos/$hash.json");
    }

    public function test_my_premium_editais_requires_correct_role_and_session(): void
    {
        $url='https://api.tapiocageek.com.br/api/meus-editais-premium';
        $this->getJson($url)->assertUnauthorized();
        DB::table('usuarios')->insert(['id'=>1,'nome'=>'Pessoa','email'=>'p@example.com',
            'papel'=>'USUARIO','ativo'=>true]);
        DB::table('sessoes')->insert(['token_hash'=>hash('sha256','test-token'),
            'usuario_id'=>1,'expira_em'=>gmdate('Y-m-d H:i:s',time()+3600)]);
        $this->publish([['id' => 'e1', 'titulo' => 'Edital Um', 'estado' => 'pendente']]);
        $this->call('GET', $url, [], ['sessao'=>'test-token'])
            ->assertOk()->assertJsonPath('0.id','e1');
        DB::table('usuarios')->where('id',1)->update(['papel'=>'ADMIN']);
        $this->call('GET', $url, [], ['sessao'=>'test-token'])->assertForbidden();
    }
}
