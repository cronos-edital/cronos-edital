<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/** Tabela do ranking por concurso (#38). Só é necessária para ligar o recurso. */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('ranking_semanal', function (Blueprint $table): void {
            $table->char('participante', 64);
            $table->string('concurso', 120);
            $table->char('semana', 8);
            $table->string('apelido', 24);
            $table->unsignedSmallInteger('minutos');
            $table->unsignedSmallInteger('acertos');
            $table->unsignedSmallInteger('questoes');
            $table->primary(['participante', 'concurso', 'semana']);
            $table->index(['concurso', 'semana']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('ranking_semanal');
    }
};
