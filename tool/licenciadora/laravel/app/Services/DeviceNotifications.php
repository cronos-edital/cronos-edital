<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;

class DeviceNotifications
{
    private function device(?string $bearer, ?string $code): array
    {
        if (! $bearer || ! $code) return [401, null];
        $id = DB::table('licencas as l')->join('dispositivos as d', 'd.id', '=', 'l.dispositivo_id')
            ->join('usuarios as u', 'u.id', '=', 'l.usuario_id')
            ->where('l.codigo', $bearer)->where('d.device_hash', strtoupper(trim($code)))
            ->where('l.ativa', true)->where('d.liberado', true)->where('u.ativo', true)
            ->where('l.valido_ate', '>', gmdate('Y-m-d H:i:s'))->value('d.id');
        return $id === null ? [403, null] : [200, (int) $id];
    }

    private function item(object $row): array
    {
        $item = (array) $row;
        $item['id'] = (int) $item['id'];
        foreach (['criado_em', 'lido_em'] as $field) {
            if ($item[$field] !== null) {
                $item[$field] = (new \DateTimeImmutable($item[$field], new \DateTimeZone('UTC')))
                    ->format('Y-m-d\TH:i:s.u\Z');
            }
        }
        return $item;
    }

    public function list(?string $bearer, ?string $code): array
    {
        [$status, $id] = $this->device($bearer, $code);
        if ($status !== 200) return [$status, ['erro'=>$status === 401 ? 'Licença e dispositivo obrigatórios.' : 'Licença inválida ou expirada.']];
        $items = DB::table('notificacoes_editais')->where('dispositivo_id', $id)
            ->orderByDesc('criado_em')->orderByDesc('id')->limit(100)
            ->get(['id','edital_id','titulo','orgao','criado_em','lido_em'])->map(fn ($r) => $this->item($r))->all();
        $unread = DB::table('notificacoes_editais')->where('dispositivo_id', $id)->whereNull('lido_em')->count();
        return [200, ['items'=>$items, 'unreadCount'=>$unread]];
    }

    public function markRead(int $notificationId, ?string $bearer, ?string $code): array
    {
        [$status, $id] = $this->device($bearer, $code);
        if ($status !== 200) return [$status, ['erro'=>$status === 401 ? 'Licença e dispositivo obrigatórios.' : 'Licença inválida ou expirada.']];
        return DB::transaction(function () use ($notificationId, $id): array {
            $query = DB::table('notificacoes_editais')->where('id', $notificationId)->where('dispositivo_id', $id);
            $query->whereNull('lido_em')->update(['lido_em'=>gmdate('Y-m-d H:i:s.u')]);
            $row = DB::table('notificacoes_editais')->where('id', $notificationId)->where('dispositivo_id', $id)
                ->first(['id','edital_id','titulo','orgao','criado_em','lido_em']);
            return $row ? [200, $this->item($row)] : [404, ['erro'=>'Notificação não encontrada.']];
        });
    }
}
