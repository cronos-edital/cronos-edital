<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;
use RuntimeException;

class FreeQuota
{
    private function month(): string { return gmdate('Y-m'); }

    private function count(string $code, string $month): int
    {
        return DB::table('uso_premium_gratuito')->where('device_code', $code)
            ->where('mes_referencia', $month)->count();
    }

    public function status(string $code): array
    {
        $month = $this->month();
        $used = $this->count($code, $month);
        return ['mes'=>$month, 'usados'=>$used, 'limite'=>3, 'restantes'=>max(0, 3-$used)];
    }

    public function consume(string $code, string $editalId): array
    {
        $month = $this->month();
        $mysql = DB::connection()->getDriverName() === 'mysql';
        $lock = hash('sha256', $code.':'.$month);
        if ($mysql && (int) DB::selectOne('SELECT GET_LOCK(?, 5) AS acquired', [$lock])->acquired !== 1) {
            throw new RuntimeException('Cota temporariamente indisponível.');
        }
        try {
            return DB::transaction(function () use ($code, $month, $editalId): array {
                $base = DB::table('uso_premium_gratuito')->where('device_code', $code)
                    ->where('mes_referencia', $month);
                $existing = (clone $base)->where('edital_id', $editalId)->exists();
                $used = $this->count($code, $month);
                $allowed = $existing || $used < 3;
                if ($allowed && ! $existing) {
                    DB::table('uso_premium_gratuito')->insertOrIgnore([
                        'device_code'=>$code, 'mes_referencia'=>$month, 'edital_id'=>$editalId,
                    ]);
                    $used = $this->count($code, $month);
                }
                return [$allowed ? 200 : 403,
                    ['permitido'=>$allowed, 'mes'=>$month, 'usados'=>$used,
                        'restantes'=>max(0, 3-$used)]];
            });
        } finally {
            if ($mysql) DB::select('SELECT RELEASE_LOCK(?)', [$lock]);
        }
    }
}
