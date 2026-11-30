<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;
use InvalidArgumentException;

class CandidateReview
{
    public function pending(): array
    {
        return DB::table('editais_candidatos')->where('status','pendente')->orderByDesc('criado_em')
            ->get()->map(function ($row): array {
                $item=(array) $row;
                $item['id']=(int) $item['id'];
                $item['criado_em']=(new \DateTimeImmutable($item['criado_em'],new \DateTimeZone('UTC')))
                    ->format('Y-m-d\TH:i:s.u\Z');
                return $item;
            })->all();
    }

    public function review(int $id, string $action, array $data): array
    {
        if (! in_array($action,['aprovar','rejeitar'],true)) throw new InvalidArgumentException('Ação inválida.');
        return DB::transaction(function () use ($id,$action,$data): array {
            $candidate=DB::table('editais_candidatos')->where('id',$id)->lockForUpdate()->first();
            if (! $candidate || $candidate->status!=='pendente') {
                return [409,['erro'=>'Candidato indisponível para revisão.']];
            }
            if ($action==='rejeitar') {
                DB::table('editais_candidatos')->where('id',$id)->update(['status'=>'rejeitado',
                    'revisado_em'=>gmdate('Y-m-d H:i:s.u')]);
                return [200,['ok'=>true]];
            }
            foreach (['titulo'=>200,'orgao'=>160,'banca'=>160,'cargo'=>160,'salario'=>160,'materias'=>4000] as $field=>$max) {
                if (isset($data[$field]) && ! is_string($data[$field])) throw new InvalidArgumentException("Campo $field inválido.");
                if (mb_strlen(trim($data[$field] ?? ''))>$max) throw new InvalidArgumentException("Campo $field inválido.");
            }
            $title=trim($data['titulo'] ?? '');
            if ($title==='') throw new InvalidArgumentException('Título obrigatório.');
            $editalId='candidato-'.$id;
            DB::table('editais')->insert(['id'=>$editalId,'titulo'=>$title,'orgao'=>trim($data['orgao'] ?? ''),
                'banca'=>trim($data['banca'] ?? '')
                    ?: BancaDetector::detect(($candidate->titulo ?? '').' '.($candidate->resumo ?? '')),
                'cargo'=>trim($data['cargo'] ?? '') ?: $candidate->cargo,
                'ano'=>gmdate('Y'),'descricao'=>'Fonte: '.$candidate->link_fonte,
                'pasta'=>'','arquivo'=>'','imagem'=>'','premium'=>true,
                'salario'=>trim($data['salario'] ?? '') ?: $candidate->salario,
                'materias'=>trim($data['materias'] ?? ''), 'criado_em'=>gmdate('Y-m-d H:i:s.u')]);
            DB::table('editais_candidatos')->where('id',$id)->update(['status'=>'aprovado',
                'revisado_em'=>gmdate('Y-m-d H:i:s.u'),'edital_id'=>$editalId]);
            $result=(array) DB::table('editais')->where('id',$editalId)->first();
            $result['premium']=true;
            $result['criado_em']=(new \DateTimeImmutable($result['criado_em'],new \DateTimeZone('UTC')))
                ->format('Y-m-d\TH:i:s.u\Z');
            return [200,$result];
        });
    }
}
