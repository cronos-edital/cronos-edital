<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;

/** Exclusão definitiva da conta de assinante e dos dados ligados a ela (#49). */
class AccountDeletion
{
    public function delete(int $userId, string $email): void
    {
        DB::transaction(function () use ($userId, $email): void {
            $devices = DB::table('dispositivos')->where('usuario_id', $userId)->pluck('device_hash');
            DB::table('uso_premium_gratuito')->whereIn('device_code', $devices)->delete();
            // A ordem respeita as chaves estrangeiras.
            foreach (['notificacoes_editais', 'licencas', 'dispositivos', 'sessoes'] as $table) {
                DB::table($table)->where('usuario_id', $userId)->delete();
            }
            DB::table('leads_marketing')->whereRaw('LOWER(email) = ?', [mb_strtolower($email)])->delete();
            DB::table('usuarios')->where('id', $userId)->where('papel', 'USUARIO')->delete();
        });
    }
}
