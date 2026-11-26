<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Services\LegacyAuth;
use App\Services\LicenseIssuer;
use DomainException;
use Illuminate\Database\QueryException;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use InvalidArgumentException;
use JsonException;
use RuntimeException;

class UsersController extends Controller
{
    public function __construct(private readonly LicenseIssuer $licenses) {}

    private function rows(): array
    {
        return DB::table('usuarios as u')->leftJoin('dispositivos as d', 'd.usuario_id','=','u.id')
            ->leftJoin('licencas as l', function ($join): void {
                $join->on('l.usuario_id','=','u.id')->where('l.ativa','=',1);
            })->where('u.papel','USUARIO')->orderByDesc('u.id')
            ->get(['u.id','u.nome','u.email','u.papel','u.plano_dias','u.ativo','u.criado_em',
                'd.device_hash','d.liberado','l.valido_ate','l.ativa'])->map(function ($row): array {
                    $item=(array) $row;
                    $item['id']=(int) $item['id'];
                    $item['plano_dias']=$item['plano_dias']===null ? null : (int) $item['plano_dias'];
                    foreach (['ativo','liberado','ativa'] as $key) {
                        $item[$key]=$item[$key]===null ? null : (bool) $item[$key];
                    }
                    foreach (['criado_em','valido_ate'] as $key) {
                        if ($item[$key] !== null) $item[$key]=(new \DateTimeImmutable($item[$key],
                            new \DateTimeZone('UTC')))->format('Y-m-d\TH:i:s.u\Z');
                    }
                    return $item;
                })->all();
    }

    private function one(int $id): ?array
    {
        foreach ($this->rows() as $row) if ($row['id'] === $id) return $row;
        return null;
    }

    private function data(Request $request): array
    {
        try { $data=json_decode($request->getContent(), true, 32, JSON_THROW_ON_ERROR); }
        catch (JsonException) { throw new InvalidArgumentException('JSON inválido.'); }
        if (! is_array($data) || array_is_list($data)) throw new InvalidArgumentException('Dados inválidos.');
        if (array_diff(array_keys($data), ['nome','email','senha','planoDias','ativo'])) {
            throw new InvalidArgumentException('Campo não permitido.');
        }
        return $data;
    }

    private function text(array $data, string $field, int $limit, bool $required = false): string
    {
        if (isset($data[$field]) && ! is_string($data[$field])) throw new InvalidArgumentException("Campo $field inválido.");
        $value=trim($data[$field] ?? '');
        if (mb_strlen($value)>$limit || ($required && $value==='')) throw new InvalidArgumentException("Campo $field inválido.");
        return $value;
    }

    private function plan(mixed $value): ?int
    {
        if (! in_array($value, [30,60,90,365,null], true)) throw new InvalidArgumentException('Plano inválido.');
        return $value;
    }

    public function index() { return response()->json($this->rows()); }

    public function store(Request $request)
    {
        try {
            $data=$this->data($request);
            $name=$this->text($data,'nome',120,true);
            $email=mb_strtolower($this->text($data,'email',255,true));
            $password=$this->text($data,'senha',1024,true);
            if (! filter_var($email,FILTER_VALIDATE_EMAIL) || mb_strlen($password)<8) {
                throw new InvalidArgumentException('E-mail ou senha inválidos.');
            }
            $plan=$this->plan($data['planoDias'] ?? null);
            $salt=strtr(base64_encode(random_bytes(16)),'+/','-_');
            $id=DB::table('usuarios')->insertGetId(['nome'=>$name,'email'=>$email,
                'senha_hash'=>LegacyAuth::passwordHash($password,$salt),'senha_salt'=>$salt,
                'papel'=>'USUARIO','plano_dias'=>$plan,'criado_em'=>gmdate('Y-m-d H:i:s.u')]);
            return response()->json($this->one($id), 201);
        } catch (InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()], 400);
        } catch (QueryException $error) {
            if ((string) $error->getCode()==='23000' || (string) $error->getCode()==='19') {
                return response()->json(['erro'=>'Registro duplicado ou vinculado.'],409);
            }
            throw $error;
        }
    }

    public function update(Request $request, int $id)
    {
        if (! $this->one($id)) return response()->json(['erro'=>'Usuário não encontrado.'],404);
        try {
            $data=$this->data($request); $changes=[];
            foreach (['nome'=>120,'email'=>255] as $field=>$limit) {
                if (! array_key_exists($field,$data)) continue;
                $value=$this->text($data,$field,$limit,true);
                if ($field==='email') {
                    $value=mb_strtolower($value);
                    if (! filter_var($value,FILTER_VALIDATE_EMAIL)) throw new InvalidArgumentException('E-mail inválido.');
                }
                $changes[$field]=$value;
            }
            if (array_key_exists('planoDias',$data)) $changes['plano_dias']=$this->plan($data['planoDias']);
            if (array_key_exists('ativo',$data)) {
                if (! is_bool($data['ativo'])) throw new InvalidArgumentException('Estado inválido.');
                $changes['ativo']=$data['ativo'];
            }
            if (isset($data['senha']) && $data['senha']!=='') {
                $password=$this->text($data,'senha',1024,true);
                if (mb_strlen($password)<8) throw new InvalidArgumentException('Senha inválida.');
                $salt=strtr(base64_encode(random_bytes(16)),'+/','-_');
                $changes['senha_salt']=$salt;
                $changes['senha_hash']=LegacyAuth::passwordHash($password,$salt);
            }
            if ($changes) DB::table('usuarios')->where('id',$id)->where('papel','USUARIO')->update($changes);
            return response()->json($this->one($id));
        } catch (InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()], 400);
        }
    }

    public function grant(int $id) { return $this->emit($id, false); }

    public function renew(int $id) { return $this->emit($id, true); }

    public function device(Request $request, int $id)
    {
        try {
            $data=json_decode($request->getContent(), true, 32, JSON_THROW_ON_ERROR);
            if (! is_array($data) || ! is_string($data['deviceCode'] ?? null)) {
                throw new InvalidArgumentException('Informe o deviceCode.');
            }
            $this->licenses->replaceDevice($id, $data['deviceCode']);
            return response()->json($this->one($id));
        } catch (JsonException|InvalidArgumentException $error) {
            return response()->json(['erro'=>$error->getMessage()], 400);
        } catch (DomainException $error) {
            return response()->json(['erro'=>$error->getMessage()], 409);
        }
    }

    private function emit(int $id, bool $renew)
    {
        try { return response()->json($this->licenses->issue($id, $renew)); }
        catch (DomainException $error) { return response()->json(['erro'=>$error->getMessage()],409); }
        catch (RuntimeException $error) {
            report($error);
            return response()->json(['erro'=>'Emissão indisponível.'],503);
        }
    }
}
