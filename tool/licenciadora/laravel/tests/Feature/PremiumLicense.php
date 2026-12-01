<?php

namespace Tests\Feature;

use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/** Tabelas mínimas e uma licença ativa para os recursos Premium do servidor. */
trait PremiumLicense
{
    private function token(string $device = 'ABCDEFGHIJKLMNOPQRSTUV'): string
    {
        return rtrim(strtr(base64_encode(json_encode(['deviceCode' => $device])), '+/', '-_'), '=').'.c2lnbmF0dXJl';
    }

    private function createLicense(): void
    {
        Schema::create('usuarios', function (Blueprint $t) { $t->id(); $t->boolean('ativo')->default(true); });
        Schema::create('licencas', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->unsignedBigInteger('dispositivo_id')->nullable();
            $t->text('codigo');
            $t->dateTime('valido_ate'); $t->boolean('ativa')->default(true);
        });
        Schema::create('dispositivos', function (Blueprint $t) {
            $t->id(); $t->unsignedBigInteger('usuario_id'); $t->string('device_hash');
        });
        DB::table('usuarios')->insert(['id' => 1]);
        DB::table('licencas')->insert(['usuario_id' => 1, 'codigo' => $this->token(),
            'valido_ate' => gmdate('Y-m-d H:i:s', time() + 3600)]);
    }

    private function dropLicense(): void
    {
        Schema::dropIfExists('licencas'); Schema::dropIfExists('dispositivos'); Schema::dropIfExists('usuarios');
    }
}
