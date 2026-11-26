<?php

namespace App\Console\Commands;

use App\Services\LegacyAuth;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/** Cria o primeiro administrador de uma instalação nova; não altera contas existentes. */
class CriarAdmin extends Command
{
    protected $signature = 'cronos:criar-admin {email} {--nome=Administrador}';
    protected $description = 'Cria uma conta de administrador do painel (senha pedida no terminal)';

    public function handle(): int
    {
        $email = mb_strtolower(trim($this->argument('email')));
        if (! filter_var($email, FILTER_VALIDATE_EMAIL)) {
            $this->error('E-mail inválido.');
            return self::FAILURE;
        }
        if (DB::table('usuarios')->where('email', $email)->exists()) {
            $this->error('Já existe uma conta com este e-mail.');
            return self::FAILURE;
        }
        $password = trim((string) $this->secret('Senha (mínimo 8 caracteres)'));
        if (mb_strlen($password) < 8) {
            $this->error('Senha inválida.');
            return self::FAILURE;
        }
        $salt = strtr(base64_encode(random_bytes(16)), '+/', '-_');
        DB::table('usuarios')->insert(['nome' => $this->option('nome'), 'email' => $email,
            'senha_hash' => LegacyAuth::passwordHash($password, $salt), 'senha_salt' => $salt,
            'papel' => 'ADMIN', 'criado_em' => gmdate('Y-m-d H:i:s.u')]);
        $this->info('Administrador criado.');
        return self::SUCCESS;
    }
}
