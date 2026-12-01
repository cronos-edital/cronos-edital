<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use JsonException;

class SettingsController extends Controller
{
    private const FIELDS = [
        'nomeSite'=>'nome_site', 'descricao'=>'descricao', 'contatoEmail'=>'contato_email',
        'whatsapp'=>'whatsapp','rodape'=>'rodape','aviso'=>'aviso','catalogoUrl'=>'catalogo_url',
        'tempoSessaoHoras'=>'tempo_sessao_horas',
    ];
    /** Opções retiradas por não terem efeito (#52); clientes antigos ainda as enviam. */
    private const REMOVED = ['planosAtivos','diasPadraoPlano','liberacaoAutomatica',
        'manutencao','permitirAutoCadastro'];
    private const CATALOG_URL = 'https://api.tapiocageek.com.br/catalog.json';

    private function values(): array
    {
        $result = [
            'nomeSite'=>'Cronos Edital','descricao'=>'Concursos públicos com foco em editais e estudos.',
            'contatoEmail'=>(string) config('cronos.contact_email'),'whatsapp'=>'','rodape'=>'Licenciamento seguro',
            'aviso'=>'','catalogoUrl'=>self::CATALOG_URL,'tempoSessaoHoras'=>12,
        ];
        $rows=DB::table('configuracoes_site')->pluck('valor','chave');
        foreach (self::FIELDS as $name=>$column) {
            $value=$rows[$column] ?? null;
            if ($value===null || $value==='') continue;
            $result[$name]=$name==='tempoSessaoHoras' ? (int) $value : $value;
        }
        return $result;
    }

    public function index() { return response()->json($this->values()); }

    public function update(Request $request)
    {
        try {
            $data=json_decode($request->getContent(),true,32,JSON_THROW_ON_ERROR);
            if (! is_array($data) || array_is_list($data)) throw new InvalidArgumentException('Dados inválidos.');
            $data=array_diff_key($data,array_flip(self::REMOVED));
            foreach ($data as $key=>$value) {
                if (! isset(self::FIELDS[$key])) throw new InvalidArgumentException('Configuração desconhecida.');
                if ($key==='tempoSessaoHoras') {
                    if (! is_int($value) || $value<1 || $value>168) throw new InvalidArgumentException('Duração de sessão inválida.');
                } elseif ($key==='catalogoUrl') {
                    if ($value!==self::CATALOG_URL) throw new InvalidArgumentException('Origem do catálogo inválida.');
                } elseif (! is_string($value) || mb_strlen($value)>500) {
                    throw new InvalidArgumentException('Configuração inválida.');
                }
            }
            DB::transaction(function () use ($data): void {
                foreach ($data as $key=>$value) {
                    DB::table('configuracoes_site')->updateOrInsert(['chave'=>self::FIELDS[$key]],['valor'=>(string) $value]);
                }
            });
            return response()->json($this->values());
        } catch (JsonException|InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()],400);
        }
    }
}
