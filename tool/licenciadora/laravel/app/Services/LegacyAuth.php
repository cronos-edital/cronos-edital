<?php

namespace App\Services;

use Illuminate\Support\Facades\DB;
use RuntimeException;

class LegacyAuth
{
    public function authenticate(string $email, string $password): ?array
    {
        $user = DB::table('usuarios')->where('email', mb_strtolower(trim($email)))
            ->where('ativo', true)->first();
        if (! $user || ! hash_equals($user->senha_hash, self::passwordHash($password, $user->senha_salt))) {
            return null;
        }
        return self::userJson($user);
    }

    public static function passwordHash(string $password, string $salt): string
    {
        $value = $salt.':'.$password;
        for ($i = 0; $i < 120000; ++$i) {
            $value = hash('sha256', $value, true);
        }
        return strtr(base64_encode($value), '+/', '-_');
    }

    public function sessionDuration(): int
    {
        $raw = DB::table('configuracoes_site')->where('chave', 'tempo_sessao_horas')->value('valor');
        if ($raw === null || trim((string) $raw) === '') {
            return 12;
        }
        $hours = filter_var($raw, FILTER_VALIDATE_INT);
        if ($hours === false || $hours < 1 || $hours > 168) {
            throw new RuntimeException('Duração de sessão inválida.');
        }
        return $hours;
    }

    public function createSession(int $userId, int $hours): string
    {
        $token = strtr(base64_encode(random_bytes(32)), '+/', '-_');
        DB::table('sessoes')->insert([
            'token_hash' => hash('sha256', $token), 'usuario_id' => $userId,
            'expira_em' => gmdate('Y-m-d H:i:s', time() + $hours * 3600),
        ]);
        return $token;
    }

    public function currentUser(?string $token): ?array
    {
        if (! $token) return null;
        $row = DB::table('sessoes as s')->join('usuarios as u', 'u.id', '=', 's.usuario_id')
            ->where('s.token_hash', hash('sha256', $token))
            ->where('s.expira_em', '>', gmdate('Y-m-d H:i:s'))
            ->where('u.ativo', true)->select('u.*')->first();
        return $row ? self::userJson($row) : null;
    }

    public function logout(?string $token): void
    {
        if ($token) DB::table('sessoes')->where('token_hash', hash('sha256', $token))->delete();
    }

    private static function userJson(object $row): array
    {
        return ['id' => (int) $row->id, 'nome' => $row->nome, 'email' => $row->email,
            'papel' => $row->papel, 'planoDias' => $row->plano_dias === null ? null : (int) $row->plano_dias];
    }
}
