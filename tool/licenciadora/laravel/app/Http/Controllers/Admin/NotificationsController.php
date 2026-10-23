<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Services\Catalog;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use JsonException;

class NotificationsController extends Controller
{
    public function __construct(private readonly Catalog $catalog) {}

    public function store(Request $request, int $id)
    {
        try {
            $input=json_decode($request->getContent(),true,32,JSON_THROW_ON_ERROR);
            $editalId=is_array($input) ? ($input['editalId'] ?? null) : null;
            if (! is_string($editalId) || strlen($editalId)>255
                || ! preg_match('/^[a-z0-9-]+$/D',$editalId)) {
                throw new InvalidArgumentException('editalId inválido.');
            }
            $device=DB::table('usuarios as u')->join('dispositivos as d','d.usuario_id','=','u.id')
                ->join('licencas as l',function ($join): void {
                    $join->on('l.dispositivo_id','=','d.id')->where('l.ativa','=',1);
                })->where('u.id',$id)->where('u.ativo',true)->where('d.liberado',true)
                ->where('l.valido_ate','>',gmdate('Y-m-d H:i:s'))->value('d.id');
            if (! $device) return response()->json(['erro'=>'Assinante não elegível.'],409);
            $item=DB::table('editais')->where('id',$editalId)->where('premium',true)
                ->first(['titulo','orgao']);
            if (! $item) {
                foreach ($this->catalog->list() as $candidate) {
                    if ($candidate['id']===$editalId) {
                        $item=(object) $candidate;
                        break;
                    }
                }
            }
            if (! $item) return response()->json(['erro'=>'Edital não encontrado.'],404);
            $notificationId=DB::table('notificacoes_editais')->insertGetId([
                'usuario_id'=>$id,'dispositivo_id'=>$device,'edital_id'=>$editalId,
                'titulo'=>$item->titulo,'orgao'=>$item->orgao,
            ]);
            $result=(array) DB::table('notificacoes_editais')->where('id',$notificationId)->first();
            $result['id']=(int) $result['id'];
            $result['criado_em']=(new \DateTimeImmutable($result['criado_em'],new \DateTimeZone('UTC')))
                ->format('Y-m-d\TH:i:s.u\Z');
            return response()->json($result,201);
        } catch (JsonException|InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()],400);
        }
    }
}
