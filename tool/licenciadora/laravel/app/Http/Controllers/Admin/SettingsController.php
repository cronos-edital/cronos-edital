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
        'planosAtivos'=>'planos_ativos','diasPadraoPlano'=>'dias_padrao_plano',
        'tempoSessaoHoras'=>'tempo_sessao_horas','liberacaoAutomatica'=>'liberacao_automatica',
        'manutencao'=>'manutencao','permitirAutoCadastro'=>'permitir_auto_cadastro',
    ];
    private const PLANS = [30,60,90,365,null];
    private const CATALOG_URL = 'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json';

    private function values(): array
    {
        $result = [
            'nomeSite'=>'Cronos Edital','descricao'=>'Concursos públicos com foco em editais e estudos.',
            'contatoEmail'=>'contato@cronosedital.app','whatsapp'=>'','rodape'=>'Licenciamento seguro',
            'aviso'=>'','catalogoUrl'=>self::CATALOG_URL,'planosAtivos'=>self::PLANS,
            'diasPadraoPlano'=>30,'tempoSessaoHoras'=>12,'liberacaoAutomatica'=>false,
            'manutencao'=>false,'permitirAutoCadastro'=>false,
        ];
        $rows=DB::table('configuracoes_site')->pluck('valor','chave');
        foreach (self::FIELDS as $name=>$column) {
            $value=$rows[$column] ?? null;
            if ($value===null || $value==='') continue;
            $result[$name]=match ($name) {
                'planosAtivos'=>array_map(fn ($plan)=>$plan==='vitalicio' ? null : (int) $plan,explode(',',$value)),
                'diasPadraoPlano'=>$value==='vitalicio' ? null : (int) $value,
                'tempoSessaoHoras'=>(int) $value,
                'liberacaoAutomatica','manutencao','permitirAutoCadastro'=>$value==='true',
                default=>$value,
            };
        }
        return $result;
    }

    public function index() { return response()->json($this->values()); }

    public function update(Request $request)
    {
        try {
            $data=json_decode($request->getContent(),true,32,JSON_THROW_ON_ERROR);
            if (! is_array($data) || array_is_list($data)) throw new InvalidArgumentException('Dados inválidos.');
            $next=$this->values();
            foreach ($data as $key=>$value) {
                if (! isset(self::FIELDS[$key])) throw new InvalidArgumentException('Configuração desconhecida.');
                if ($key==='planosAtivos') {
                    if (! is_array($value) || ! array_is_list($value) || count($value)<1 || count($value)>5) {
                        throw new InvalidArgumentException('Planos inválidos.');
                    }
                    foreach ($value as $plan) if (! in_array($plan,self::PLANS,true)) throw new InvalidArgumentException('Plano inválido.');
                    if (count(array_unique(array_map(fn ($p)=>$p ?? 'vitalicio',$value)))!==count($value)) {
                        throw new InvalidArgumentException('Planos duplicados.');
                    }
                } elseif ($key==='diasPadraoPlano') {
                    if (! in_array($value,self::PLANS,true)) throw new InvalidArgumentException('Plano inválido.');
                } elseif ($key==='tempoSessaoHoras') {
                    if (! is_int($value) || $value<1 || $value>168) throw new InvalidArgumentException('Duração de sessão inválida.');
                } elseif (in_array($key,['liberacaoAutomatica','manutencao','permitirAutoCadastro'],true)) {
                    if (! is_bool($value)) throw new InvalidArgumentException('Configuração inválida.');
                } elseif ($key==='catalogoUrl') {
                    if ($value!==self::CATALOG_URL) throw new InvalidArgumentException('Origem do catálogo inválida.');
                } elseif (! is_string($value) || mb_strlen($value)>500) {
                    throw new InvalidArgumentException('Configuração inválida.');
                }
                $next[$key]=$value;
            }
            if (! in_array($next['diasPadraoPlano'],$next['planosAtivos'],true)) {
                throw new InvalidArgumentException('Plano padrão não está ativo.');
            }
            DB::transaction(function () use ($data): void {
                foreach ($data as $key=>$value) {
                    $stored=match ($key) {
                        'planosAtivos'=>implode(',',array_map(fn ($p)=>$p ?? 'vitalicio',$value)),
                        'diasPadraoPlano'=>$value ?? 'vitalicio',
                        'liberacaoAutomatica','manutencao','permitirAutoCadastro'=>$value ? 'true' : 'false',
                        default=>(string) $value,
                    };
                    DB::table('configuracoes_site')->updateOrInsert(['chave'=>self::FIELDS[$key]],['valor'=>$stored]);
                }
            });
            return response()->json($this->values());
        } catch (JsonException|InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()],400);
        }
    }
}
