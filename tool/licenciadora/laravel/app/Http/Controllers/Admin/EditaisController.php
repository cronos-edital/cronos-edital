<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use JsonException;

class EditaisController extends Controller
{
    private const FIELDS = ['titulo'=>200,'orgao'=>160,'banca'=>120,'cargo'=>160,'ano'=>4,
        'descricao'=>500,'pasta'=>200,'arquivo'=>500,'imagem'=>500,'salario'=>160,'materias'=>4000];

    private function serialize(object $row): array
    {
        $item=(array) $row;
        $item['premium']=(bool) $item['premium'];
        $item['criado_em']=(new \DateTimeImmutable($item['criado_em'],new \DateTimeZone('UTC')))
            ->format('Y-m-d\TH:i:s.u\Z');
        return $item;
    }

    private function data(Request $request, ?object $existing=null): array
    {
        try { $input=json_decode($request->getContent(),true,32,JSON_THROW_ON_ERROR); }
        catch (JsonException) { throw new InvalidArgumentException('JSON inválido.'); }
        if (! is_array($input) || array_is_list($input) || array_diff(array_keys($input),
            [...array_keys(self::FIELDS),'premium'])) throw new InvalidArgumentException('Dados inválidos.');
        $data=array_merge($existing ? (array) $existing : [],$input);
        $result=[];
        foreach (self::FIELDS as $field=>$max) {
            if (isset($data[$field]) && ! is_string($data[$field])) throw new InvalidArgumentException("Campo $field inválido.");
            $value=trim($data[$field] ?? '');
            if (mb_strlen($value)>$max || ($field==='titulo' && $value==='')) {
                throw new InvalidArgumentException("Campo $field inválido.");
            }
            $result[$field]=$value;
        }
        if ($result['ano']!=='' && ! preg_match('/^(19|20)\d{2}$/D',$result['ano'])) {
            throw new InvalidArgumentException('Ano inválido.');
        }
        foreach (['arquivo'=>['json','pdf'],'imagem'=>['png','jpg','jpeg']] as $field=>$extensions) {
            $value=$result[$field];
            if ($value!=='' && (str_starts_with($value,'/') || str_contains($value,'\\')
                || preg_match('~(^|/)\.\.?(/|$)|(^|/)/|[?#%:]~',$value)
                || ! in_array(strtolower(pathinfo($value,PATHINFO_EXTENSION)),$extensions,true))) {
                throw new InvalidArgumentException("Caminho $field inválido.");
            }
        }
        $premium=$data['premium'] ?? false;
        if (! is_bool($premium) && $premium!==0 && $premium!==1) {
            throw new InvalidArgumentException('Premium inválido.');
        }
        $result['premium']=(int) $premium;
        $folder=$result['pasta']!=='' ? $result['pasta'] :
            ($result['arquivo']!=='' ? dirname($result['arquivo']) : $result['titulo']);
        $result['pasta']=$folder==='.' ? $result['titulo'] : $folder;
        return $result;
    }

    public function index()
    {
        return response()->json(DB::table('editais')->orderByDesc('criado_em')->get()
            ->map(fn ($row)=>$this->serialize($row)));
    }

    public function store(Request $request)
    {
        try {
            $data=$this->data($request);
            $slug=trim(preg_replace('/[^a-z0-9]+/','-',strtolower(iconv('UTF-8','ASCII//TRANSLIT',$data['titulo']) ?: $data['titulo'])),'-');
            $id=substr($slug,0,80).'-'.substr(hash('sha256',mb_strtolower($data['titulo'].'|'.$data['pasta'])),0,6);
            DB::table('editais')->insert(['id'=>$id,...$data,'criado_em'=>gmdate('Y-m-d H:i:s.u')]);
            return response()->json($this->serialize(DB::table('editais')->where('id',$id)->first()),201);
        } catch (InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()],400);
        }
    }

    public function update(Request $request, string $id)
    {
        $existing=DB::table('editais')->where('id',$id)->first();
        if (! $existing) return response()->json(['erro'=>'Edital não encontrado.'],404);
        try {
            DB::table('editais')->where('id',$id)->update($this->data($request,$existing));
            return response()->json($this->serialize(DB::table('editais')->where('id',$id)->first()));
        } catch (InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()],400);
        }
    }

    public function destroy(string $id)
    {
        if (! DB::table('editais')->where('id',$id)->delete()) {
            return response()->json(['erro'=>'Edital não encontrado.'],404);
        }
        return response()->json(['ok'=>true]);
    }
}
