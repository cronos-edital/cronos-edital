<?php

namespace App\Services;

use DomainException;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use RuntimeException;

class LicenseIssuer
{
    private const PRODUCTION_PUBLIC_KEY = 'vll3LLtqqKYvVy0rc1N9ib0j5T4LvunkIi-mooOH0XU=';

    public function __construct(private readonly ?string $privateSeed = null, private readonly string $publicKey = self::PRODUCTION_PUBLIC_KEY) {}

    private static function base64url(string $bytes): string
    {
        return strtr(base64_encode($bytes), '+/', '-_');
    }

    private static function decode(string $encoded): string|false
    {
        return base64_decode(strtr($encoded, '-_', '+/'), true);
    }

    public function register(int $userId, string $rawCode): array
    {
        $code = strtoupper(trim($rawCode));
        if (! preg_match('/^[A-Z0-9_-]{22}$/D', $code)) {
            throw new InvalidArgumentException('Código do dispositivo inválido.');
        }
        return DB::transaction(function () use ($userId, $code): array {
            $user = DB::table('usuarios')->where('id', $userId)->where('papel', 'USUARIO')
                ->where('ativo', true)->lockForUpdate()->first();
            if (! $user) throw new DomainException('Usuário não encontrado.');
            $owner = DB::table('dispositivos')->where('device_hash', $code)->first();
            if ($owner) return (int) $owner->usuario_id === $userId
                ? [200, ['deviceCode'=>$code, 'status'=>'ja_registrado']]
                : [409, ['erro'=>'Este dispositivo já está vinculado a outra conta.',
                    'codigo'=>'dispositivo_de_outro_usuario']];
            if (DB::table('dispositivos')->where('usuario_id', $userId)->exists()) {
                throw new DomainException('Esta conta já está vinculada a outro dispositivo.');
            }
            DB::table('dispositivos')->insert(['usuario_id'=>$userId, 'device_hash'=>$code,
                'criado_em'=>gmdate('Y-m-d H:i:s.u')]);
            return [201, ['deviceCode'=>$code, 'status'=>'pendente']];
        });
    }

    /**
     * Troca o dispositivo da conta e desativa a licença atual. O aparelho
     * antigo descobre a revogação em [status] na próxima consulta online.
     */
    public function replaceDevice(int $userId, string $rawCode): void
    {
        $code = strtoupper(trim($rawCode));
        if (! preg_match('/^[A-Z0-9_-]{22}$/D', $code)) {
            throw new InvalidArgumentException('Código do dispositivo inválido.');
        }
        DB::transaction(function () use ($userId, $code): void {
            $device = DB::table('dispositivos')->where('usuario_id', $userId)->lockForUpdate()->first();
            if (! $device) throw new DomainException('Usuário sem dispositivo registrado.');
            if ($device->device_hash === $code) return;
            if (DB::table('dispositivos')->where('device_hash', $code)->exists()) {
                throw new DomainException('Este dispositivo já está vinculado a outra conta.');
            }
            DB::table('dispositivos')->where('id', $device->id)
                ->update(['device_hash'=>$code, 'liberado'=>false]);
            $this->deactivate($userId);
        });
    }

    private function deactivate(int $userId): void
    {
        DB::table('licencas')->where('usuario_id', $userId)->where('ativa', true)->update(['ativa'=>false]);
    }

    public function issue(int $userId, bool $renew = false): array
    {
        $seed = self::decode($this->privateSeed ?? (string) config('cronos.license_private_key'));
        $expected = self::decode($this->publicKey);
        if ($seed === false || strlen($seed) !== SODIUM_CRYPTO_SIGN_SEEDBYTES
            || $expected === false || strlen($expected) !== SODIUM_CRYPTO_SIGN_PUBLICKEYBYTES) {
            throw new RuntimeException('Chave privada de licença não configurada.');
        }
        $keypair = sodium_crypto_sign_seed_keypair($seed);
        if (! hash_equals($expected, sodium_crypto_sign_publickey($keypair))) {
            throw new RuntimeException('Chave de licença incompatível com o aplicativo.');
        }
        return DB::transaction(function () use ($userId, $keypair, $renew): array {
            $row = DB::table('usuarios as u')->join('dispositivos as d', 'd.usuario_id', '=', 'u.id')
                ->where('u.id', $userId)->where('u.papel', 'USUARIO')->where('u.ativo', true)
                ->select('u.plano_dias', 'd.id as dispositivo_id', 'd.device_hash', 'd.liberado')
                ->lockForUpdate()->first();
            if (! $row) throw new DomainException('Usuário ou dispositivo não encontrado.');
            if (! $renew && $row->liberado) throw new DomainException('Este dispositivo já foi liberado.');
            if ($renew && ! $row->liberado) throw new DomainException('Libere o dispositivo antes de renovar.');
            $days = $row->plano_dias === null ? 365 : (int) $row->plano_dias;
            if ($days < 1 || $days > 3650) throw new InvalidArgumentException('Validade da licença inválida.');
            $issued = new \DateTimeImmutable('now', new \DateTimeZone('UTC'));
            $expires = $issued->modify('+'.$days.' days');
            $products = [$days >= 365 ? 'premium_yearly' : 'premium_monthly'];
            $payload = json_encode(['deviceCode'=>$row->device_hash,
                'expiresAt'=>$expires->format('Y-m-d\TH:i:s.u\Z'), 'products'=>$products],
                JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
            $signature = sodium_crypto_sign_detached($payload, sodium_crypto_sign_secretkey($keypair));
            $code = self::base64url($payload).'.'.self::base64url($signature);
            DB::table('dispositivos')->where('id', $row->dispositivo_id)->update(['liberado'=>true]);
            $this->deactivate($userId);
            DB::table('licencas')->insert(['usuario_id'=>$userId, 'dispositivo_id'=>$row->dispositivo_id,
                'codigo'=>$code, 'plano_dias'=>$row->plano_dias,
                'emitido_em'=>$issued->format('Y-m-d H:i:s.u'),
                'valido_ate'=>$expires->format('Y-m-d H:i:s.u')]);
            return ['codigo'=>$code, 'deviceCode'=>$row->device_hash,
                'emitidoEm'=>$issued->format('Y-m-d\TH:i:s.u\Z'),
                'validoAte'=>$expires->format('Y-m-d\TH:i:s.u\Z'), 'products'=>$products];
        });
    }

    /**
     * Estado do token apresentado. A busca é pelo próprio token, para que a
     * licença continue rastreável depois da troca de dispositivo. `substituida`
     * acompanha o código novo quando a mesma conta já tem outra licença válida
     * para o mesmo aparelho (renovação).
     *
     * @return array{status: 'ativa'|'substituida'|'revogada'|'expirada'|'desconhecida', codigo?: string}
     */
    public function status(string $token): array
    {
        if (strlen($token) > 8192 || ! preg_match('/^[A-Za-z0-9_-]+={0,2}\.[A-Za-z0-9_-]+={0,2}$/D', $token)) {
            throw new InvalidArgumentException('Token inválido.');
        }
        $payload = self::decode(explode('.', $token)[0]);
        $data = $payload === false ? null : json_decode($payload, true);
        if (! is_array($data) || ! is_string($data['deviceCode'] ?? null)) {
            throw new InvalidArgumentException('Token inválido.');
        }
        $rows = DB::table('licencas as l')->join('usuarios as u', 'u.id', '=', 'l.usuario_id')
            ->where('l.codigo', $token)
            ->get(['l.usuario_id', 'l.codigo', 'l.valido_ate', 'l.ativa', 'u.ativo']);
        foreach ($rows as $row) {
            // A comparação do banco pode ignorar maiúsculas; a assinatura não.
            if (! hash_equals($row->codigo, $token)) continue;
            if (! $row->ativo) return ['status' => 'revogada'];
            if (! $row->ativa) {
                $next = $this->replacement((int) $row->usuario_id, $data['deviceCode']);
                return $next === null ? ['status' => 'revogada']
                    : ['status' => 'substituida', 'codigo' => $next];
            }
            return ['status' => self::expired($row->valido_ate) ? 'expirada' : 'ativa'];
        }
        return ['status' => 'desconhecida'];
    }

    /** Código do aparelho de uma licença ativa, usado para autorizar recursos Premium do servidor. */
    public function activeDevice(mixed $token): ?string
    {
        if (! is_string($token)) return null;
        try {
            if ($this->status($token)['status'] !== 'ativa') return null;
        } catch (InvalidArgumentException) {
            return null;
        }

        return json_decode((string) self::decode(explode('.', $token)[0]), true)['deviceCode'];
    }

    private function replacement(int $userId, string $deviceCode): ?string
    {
        $row = DB::table('licencas as l')->join('dispositivos as d', 'd.id', '=', 'l.dispositivo_id')
            ->where('l.usuario_id', $userId)->where('l.ativa', true)
            ->where('d.device_hash', $deviceCode)->first(['l.codigo', 'l.valido_ate']);
        if (! $row || self::expired($row->valido_ate)) return null;
        // Depois de uma troca de aparelho, a licença nova é assinada para outro código.
        $payload = json_decode((string) self::decode(explode('.', $row->codigo)[0]), true);
        return ($payload['deviceCode'] ?? null) === $deviceCode ? $row->codigo : null;
    }

    private static function expired(?string $validUntil): bool
    {
        $utc = new \DateTimeZone('UTC');
        return $validUntil !== null
            && new \DateTimeImmutable($validUntil, $utc) <= new \DateTimeImmutable('now', $utc);
    }

    public function myLicense(int $userId): array
    {
        $row = DB::table('usuarios as u')->leftJoin('dispositivos as d', 'd.usuario_id', '=', 'u.id')
            ->leftJoin('licencas as l', function ($join): void {
                $join->on('l.usuario_id', '=', 'u.id')->where('l.ativa', '=', 1);
            })->where('u.id', $userId)->select('u.id', 'u.nome', 'u.email', 'u.plano_dias',
                'd.device_hash', 'l.codigo', 'l.emitido_em', 'l.valido_ate', 'l.ativa')->first();
        if (! $row) return [];
        $data = (array) $row;
        foreach (['emitido_em', 'valido_ate'] as $field) {
            if ($data[$field] !== null) {
                $data[$field] = (new \DateTimeImmutable($data[$field], new \DateTimeZone('UTC')))
                    ->format('Y-m-d\TH:i:s.u\Z');
            }
        }
        $data['id'] = (int) $data['id'];
        $data['plano_dias'] = $data['plano_dias'] === null ? null : (int) $data['plano_dias'];
        $data['ativa'] = $data['ativa'] === null ? null : (bool) $data['ativa'];
        return $data;
    }
}
