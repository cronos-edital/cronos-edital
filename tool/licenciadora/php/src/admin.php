<?php

declare(strict_types=1);

namespace Cronos\Api;

use InvalidArgumentException;
use PDO;
use PDOException;

require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/licenses.php';

const PLANS = [30, 60, 90, 365, null];
const CONFIG_FIELDS = [
    'nomeSite' => 'nome_site', 'descricao' => 'descricao',
    'contatoEmail' => 'contato_email', 'whatsapp' => 'whatsapp',
    'rodape' => 'rodape', 'aviso' => 'aviso', 'catalogoUrl' => 'catalogo_url',
    'planosAtivos' => 'planos_ativos', 'diasPadraoPlano' => 'dias_padrao_plano',
    'tempoSessaoHoras' => 'tempo_sessao_horas',
    'liberacaoAutomatica' => 'liberacao_automatica', 'manutencao' => 'manutencao',
    'permitirAutoCadastro' => 'permitir_auto_cadastro',
];

function admin_text(array $data, string $key, int $maximum, bool $required = false): string
{
    if (isset($data[$key]) && !is_string($data[$key])) {
        throw new InvalidArgumentException("Campo $key inválido.");
    }
    $value = trim($data[$key] ?? '');
    if (mb_strlen($value) > $maximum || ($required && $value === '')) {
        throw new InvalidArgumentException("Campo $key inválido.");
    }
    return $value;
}

function plan_value($value): ?int
{
    if (!in_array($value, PLANS, true)) {
        throw new InvalidArgumentException('Plano inválido.');
    }
    return $value;
}

function users(PDO $pdo): array
{
    $rows = $pdo->query("SELECT u.id,u.nome,u.email,u.papel,u.plano_dias,u.ativo,u.criado_em,
        d.device_hash,d.liberado,l.valido_ate,l.ativa FROM usuarios u
        LEFT JOIN dispositivos d ON d.usuario_id=u.id
        LEFT JOIN licencas l ON l.usuario_id=u.id AND l.ativa=1
        WHERE u.papel='USUARIO' ORDER BY u.id DESC")->fetchAll();
    foreach ($rows as &$row) {
        $row['id'] = (int) $row['id'];
        $row['plano_dias'] = $row['plano_dias'] === null ? null : (int) $row['plano_dias'];
        foreach (['ativo', 'liberado', 'ativa'] as $field) {
            if ($row[$field] !== null) $row[$field] = (bool) $row[$field];
        }
        foreach (['criado_em', 'valido_ate'] as $field) {
            if ($row[$field] !== null) $row[$field] = mysql_iso($row[$field]);
        }
    }
    return $rows;
}

function mysql_iso(string $timestamp): string
{
    return (new \DateTimeImmutable($timestamp, new \DateTimeZone('UTC')))->format('Y-m-d\TH:i:s.u\Z');
}

function user_by_id(PDO $pdo, int $id): ?array
{
    foreach (users($pdo) as $row) {
        if ($row['id'] === $id) return $row;
    }
    return null;
}

function config_values(PDO $pdo): array
{
    $settings = [
        'nomeSite' => 'Cronos Edital',
        'descricao' => 'Concursos públicos com foco em editais e estudos.',
        'contatoEmail' => 'contato@cronosedital.app', 'whatsapp' => '',
        'rodape' => 'Licenciamento seguro', 'aviso' => '',
        'catalogoUrl' => CATALOG_BASE_URL . 'catalog.json',
        'planosAtivos' => PLANS, 'diasPadraoPlano' => 30,
        'tempoSessaoHoras' => 12, 'liberacaoAutomatica' => false,
        'manutencao' => false, 'permitirAutoCadastro' => false,
    ];
    $database = $pdo->query('SELECT chave,valor FROM configuracoes_site')->fetchAll(PDO::FETCH_KEY_PAIR);
    foreach (CONFIG_FIELDS as $name => $column) {
        if (!isset($database[$column]) || $database[$column] === '') continue;
        $value = $database[$column];
        if ($name === 'planosAtivos') {
            $settings[$name] = array_map(static fn ($p) => $p === 'vitalicio' ? null : (int) $p,
                explode(',', $value));
        } elseif ($name === 'diasPadraoPlano') {
            $settings[$name] = $value === 'vitalicio' ? null : (int) $value;
        } elseif ($name === 'tempoSessaoHoras') {
            $settings[$name] = (int) $value;
        } elseif (in_array($name, ['liberacaoAutomatica','manutencao','permitirAutoCadastro'], true)) {
            $settings[$name] = $value === 'true';
        } else {
            $settings[$name] = $value;
        }
    }
    return $settings;
}

function save_config(PDO $pdo, array $data): array
{
    $next = config_values($pdo);
    foreach ($data as $name => $value) {
        if (!isset(CONFIG_FIELDS[$name])) throw new InvalidArgumentException("Configuração desconhecida: $name.");
        if ($name === 'planosAtivos') {
            if (!is_array($value) || $value === [] || count($value) > 5) throw new InvalidArgumentException('Planos inválidos.');
            foreach ($value as $plan) plan_value($plan);
            if (count(array_unique(array_map(static fn ($p) => $p ?? 'vitalicio', $value))) !== count($value)) {
                throw new InvalidArgumentException('Planos duplicados.');
            }
        } elseif ($name === 'diasPadraoPlano') {
            plan_value($value);
        } elseif ($name === 'tempoSessaoHoras') {
            if (!is_int($value) || $value < 1 || $value > 168) throw new InvalidArgumentException('Duração de sessão inválida.');
        } elseif (in_array($name, ['liberacaoAutomatica','manutencao','permitirAutoCadastro'], true)) {
            if (!is_bool($value)) throw new InvalidArgumentException("Configuração $name inválida.");
        } elseif ($name === 'catalogoUrl') {
            if (!is_string($value) || $value !== CATALOG_BASE_URL . 'catalog.json') {
                throw new InvalidArgumentException('Origem do catálogo inválida.');
            }
        } elseif (!is_string($value) || mb_strlen($value) > 500) {
            throw new InvalidArgumentException("Configuração $name inválida.");
        }
        $next[$name] = $value;
    }
    if (!in_array($next['diasPadraoPlano'], $next['planosAtivos'], true)) {
        throw new InvalidArgumentException('Plano padrão não está ativo.');
    }
    foreach ($data as $name => $value) {
        $stored = match ($name) {
            'planosAtivos' => implode(',', array_map(static fn ($p) => $p ?? 'vitalicio', $value)),
            'diasPadraoPlano' => $value ?? 'vitalicio',
            'liberacaoAutomatica', 'manutencao', 'permitirAutoCadastro' => $value ? 'true' : 'false',
            default => (string) $value,
        };
        $pdo->prepare('INSERT INTO configuracoes_site (chave,valor) VALUES (?,?) '
            . 'ON DUPLICATE KEY UPDATE valor=VALUES(valor)')->execute([CONFIG_FIELDS[$name], $stored]);
    }
    return config_values($pdo);
}

function edital_data(array $data, ?array $existing = null): array
{
    $merged = array_merge($existing ?? [], $data);
    $result = [];
    foreach (['titulo' => 200, 'orgao' => 160, 'banca' => 120, 'cargo' => 160,
        'ano' => 4, 'descricao' => 500, 'pasta' => 200, 'arquivo' => 500,
        'imagem' => 500, 'salario' => 160, 'materias' => 4000] as $field => $max) {
        $result[$field] = admin_text($merged, $field, $max, $field === 'titulo');
    }
    if ($result['ano'] !== '' && !preg_match('/^(19|20)\d{2}$/D', $result['ano'])) {
        throw new InvalidArgumentException('Ano inválido.');
    }
    foreach (['arquivo' => ['json','pdf'], 'imagem' => ['png','jpg','jpeg']] as $field => $extensions) {
        $path = $result[$field];
        if ($path !== '' && (str_starts_with($path, '/') || str_contains($path, '\\') ||
            preg_match('~(^|/)\.\.?(/|$)|(^|/)/|[?#%:]~', $path) ||
            !in_array(strtolower(pathinfo($path, PATHINFO_EXTENSION)), $extensions, true))) {
            throw new InvalidArgumentException("Caminho $field inválido.");
        }
    }
    $premium = $merged['premium'] ?? false;
    if (!is_bool($premium) && $premium !== 0 && $premium !== 1) throw new InvalidArgumentException('Premium inválido.');
    $result['premium'] = (int) $premium;
    $folder = $result['pasta'] !== '' ? $result['pasta'] : ($result['arquivo'] !== '' ? dirname($result['arquivo']) : $result['titulo']);
    $result['pasta'] = $folder === '.' ? $result['titulo'] : $folder;
    return $result;
}

function edital_json(array $row): array
{
    $row['premium'] = (bool) $row['premium'];
    $row['criado_em'] = mysql_iso($row['criado_em']);
    return $row;
}

function admin_route(PDO $pdo, string $method, string $path, array $data): array
{
    try {
        if ($path === '/api/admin/usuarios' && $method === 'GET') return [200, users($pdo)];
        if ($path === '/api/admin/usuarios' && $method === 'POST') {
            $name = admin_text($data, 'nome', 120, true);
            $email = mb_strtolower(admin_text($data, 'email', 255, true));
            $password = admin_text($data, 'senha', 1024, true);
            if (!filter_var($email, FILTER_VALIDATE_EMAIL) || mb_strlen($password) < 8) {
                throw new InvalidArgumentException('E-mail ou senha inválidos.');
            }
            $plan = plan_value($data['planoDias'] ?? null);
            $salt = base64url(random_bytes(16));
            $statement = $pdo->prepare("INSERT INTO usuarios
                (nome,email,senha_hash,senha_salt,papel,plano_dias,criado_em)
                VALUES (?,?,?,?,'USUARIO',?,UTC_TIMESTAMP(6))");
            $statement->execute([$name,$email,password_hash_legacy($password,$salt),$salt,$plan]);
            return [201, user_by_id($pdo, (int) $pdo->lastInsertId())];
        }
        if (preg_match('~^/api/admin/usuarios/([1-9][0-9]*)$~D', $path, $match)
            && in_array($method, ['PUT', 'PATCH'], true)) {
            $id = (int) $match[1];
            if (user_by_id($pdo, $id) === null) return [404, ['erro' => 'Usuário não encontrado.']];
            $changes = [];
            $params = [];
            foreach (['nome' => 120, 'email' => 255] as $name => $max) {
                if (!array_key_exists($name, $data)) continue;
                $value = admin_text($data, $name, $max, true);
                if ($name === 'email') {
                    $value = mb_strtolower($value);
                    if (!filter_var($value, FILTER_VALIDATE_EMAIL)) throw new InvalidArgumentException('E-mail inválido.');
                }
                $changes[] = "$name = ?";
                $params[] = $value;
            }
            if (array_key_exists('planoDias', $data)) {
                $changes[] = 'plano_dias = ?';
                $params[] = plan_value($data['planoDias']);
            }
            if (array_key_exists('ativo', $data)) {
                if (!is_bool($data['ativo'])) throw new InvalidArgumentException('Estado inválido.');
                $changes[] = 'ativo = ?';
                $params[] = (int) $data['ativo'];
            }
            if (array_key_exists('senha', $data) && $data['senha'] !== '') {
                $password = admin_text($data, 'senha', 1024);
                if (mb_strlen($password) < 8) throw new InvalidArgumentException('Senha inválida.');
                $salt = base64url(random_bytes(16));
                $changes[] = 'senha_hash = ?'; $params[] = password_hash_legacy($password, $salt);
                $changes[] = 'senha_salt = ?'; $params[] = $salt;
            }
            if ($changes) {
                $params[] = $id;
                $pdo->prepare('UPDATE usuarios SET ' . implode(',', $changes)
                    . " WHERE id = ? AND papel = 'USUARIO'")->execute($params);
            }
            return [200, user_by_id($pdo, $id)];
        }
        if (preg_match('~^/api/admin/usuarios/([1-9][0-9]*)/liberar$~D', $path, $match) && $method === 'POST') {
            $seed = getenv('CRONOS_LICENSE_PRIVATE_KEY');
            if (!$seed) throw new \RuntimeException('Chave de licença ausente.');
            return [200, grant_license($pdo, (int) $match[1], $seed)];
        }
        if ($path === '/api/admin/configuracoes' && $method === 'GET') return [200, config_values($pdo)];
        if ($path === '/api/admin/configuracoes' && $method === 'PUT') return [200, save_config($pdo, $data)];
        if ($path === '/api/admin/editais' && $method === 'GET') {
            return [200, array_map('Cronos\\Api\\edital_json',
                $pdo->query('SELECT * FROM editais ORDER BY criado_em DESC')->fetchAll())];
        }
        if ($path === '/api/admin/editais' && $method === 'POST') {
            $values = edital_data($data);
            $slug = strtolower(trim(preg_replace('/[^a-z0-9]+/', '-', iconv('UTF-8','ASCII//TRANSLIT', $values['titulo']) ?: $values['titulo']), '-'));
            $id = substr($slug, 0, 80) . '-' . substr(hash('sha256', mb_strtolower($values['titulo'] . '|' . $values['pasta'])), 0, 6);
            $fields = array_keys($values);
            $columns = implode(',', array_map(static fn ($field) => "`$field`", $fields));
            $slots = implode(',', array_fill(0, count($fields) + 1, '?'));
            $statement = $pdo->prepare("INSERT INTO editais (id,$columns) VALUES ($slots)");
            $statement->execute(array_merge([$id], array_values($values)));
            $get = $pdo->prepare('SELECT * FROM editais WHERE id = ?'); $get->execute([$id]);
            return [201, edital_json($get->fetch())];
        }
        if (preg_match('~^/api/admin/editais/([a-z0-9-]+)$~D', $path, $match)) {
            $id = $match[1];
            $get = $pdo->prepare('SELECT * FROM editais WHERE id = ?'); $get->execute([$id]);
            $existing = $get->fetch();
            if (!$existing) return [404, ['erro' => 'Edital não encontrado.']];
            if ($method === 'DELETE') {
                $pdo->prepare('DELETE FROM editais WHERE id = ?')->execute([$id]);
                return [200, ['ok' => true]];
            }
            if ($method === 'PUT') {
                $values = edital_data($data, $existing);
                $fields = array_keys($values);
                $assignments = implode(',', array_map(static fn ($field) => "`$field` = ?", $fields));
                $pdo->prepare('UPDATE editais SET ' . $assignments . ' WHERE id = ?')
                    ->execute(array_merge(array_values($values), [$id]));
                $get->execute([$id]);
                return [200, edital_json($get->fetch())];
            }
        }
        if ($path === '/api/admin/leads' && $method === 'GET') {
            $rows = $pdo->query('SELECT * FROM leads_marketing ORDER BY criado_em DESC')->fetchAll();
            foreach ($rows as &$row) { $row['id'] = (int) $row['id']; $row['criado_em'] = mysql_iso($row['criado_em']); }
            return [200, $rows];
        }
        if ($path === '/api/admin/editais-candidatos' && $method === 'GET') {
            $rows = $pdo->query("SELECT * FROM editais_candidatos WHERE status='pendente' ORDER BY criado_em DESC")->fetchAll();
            foreach ($rows as &$row) { $row['id'] = (int) $row['id']; $row['criado_em'] = mysql_iso($row['criado_em']); }
            return [200, $rows];
        }
        if (preg_match('~^/api/admin/editais-candidatos/([1-9][0-9]*)/(aprovar|rejeitar)$~D', $path, $match)
            && $method === 'POST') {
            $nested = $pdo->inTransaction();
            if ($nested) $pdo->exec('SAVEPOINT review_candidate');
            else $pdo->beginTransaction();
            try {
                $get = $pdo->prepare('SELECT * FROM editais_candidatos WHERE id=? FOR UPDATE');
                $get->execute([(int) $match[1]]);
                $candidate = $get->fetch();
                if (!$candidate || $candidate['status'] !== 'pendente') {
                    if ($nested) $pdo->exec('ROLLBACK TO SAVEPOINT review_candidate');
                    else $pdo->rollBack();
                    return [409, ['erro' => 'Candidato indisponível para revisão.']];
                }
                if ($match[2] === 'rejeitar') {
                    $pdo->prepare("UPDATE editais_candidatos SET status='rejeitado',revisado_em=UTC_TIMESTAMP(6)
                        WHERE id=?")->execute([$candidate['id']]);
                    $response = ['ok' => true];
                } else {
                    $title = admin_text($data, 'titulo', 200, true);
                    $agency = admin_text($data, 'orgao', 160);
                    $id = 'candidato-' . $candidate['id'];
                    $pdo->prepare("INSERT INTO editais (id,titulo,orgao,banca,cargo,ano,descricao,pasta,arquivo,
                        imagem,premium,salario,materias) VALUES (?,?,?,'',?,YEAR(UTC_TIMESTAMP()),?,'','','',1,?,?)")
                        ->execute([$id,$title,$agency,admin_text($data,'cargo',160) ?: $candidate['cargo'],
                            'Fonte: ' . $candidate['link_fonte'],
                            admin_text($data,'salario',160) ?: $candidate['salario'],
                            admin_text($data,'materias',4000)]);
                    $pdo->prepare("UPDATE editais_candidatos SET status='aprovado',
                        revisado_em=UTC_TIMESTAMP(6),edital_id=? WHERE id=?")
                        ->execute([$id,$candidate['id']]);
                    $statement = $pdo->prepare('SELECT * FROM editais WHERE id=?');
                    $statement->execute([$id]);
                    $response = edital_json($statement->fetch());
                }
                if (!$nested) $pdo->commit();
                return [200, $response];
            } catch (\Throwable $error) {
                if ($nested) $pdo->exec('ROLLBACK TO SAVEPOINT review_candidate');
                else $pdo->rollBack();
                throw $error;
            }
        }
        if (preg_match('~^/api/admin/usuarios/([1-9][0-9]*)/notificacoes-editais$~D', $path, $match)
            && $method === 'POST') {
            $editalId = admin_text($data, 'editalId', 255, true);
            if (!preg_match('/^[a-z0-9-]+$/D', $editalId)) {
                throw new InvalidArgumentException('editalId inválido.');
            }
            $userId = (int) $match[1];
            $statement = $pdo->prepare('SELECT d.id FROM usuarios u JOIN dispositivos d ON d.usuario_id=u.id
                JOIN licencas l ON l.dispositivo_id=d.id AND l.ativa=1
                WHERE u.id=? AND u.ativo=1 AND d.liberado=1 AND
                (l.valido_ate IS NULL OR l.valido_ate>UTC_TIMESTAMP(6)) LIMIT 1');
            $statement->execute([$userId]);
            $deviceId = $statement->fetchColumn();
            if ($deviceId === false) return [409, ['erro' => 'Assinante não elegível.']];
            $statement = $pdo->prepare('SELECT titulo,orgao FROM editais WHERE id=? AND premium=1');
            $statement->execute([$editalId]);
            $edital = $statement->fetch();
            if (!$edital) {
                foreach (catalog_list($pdo) as $item) {
                    if ($item['id'] === $editalId) {
                        $edital = $item;
                        break;
                    }
                }
            }
            if (!$edital) return [404, ['erro' => 'Edital não encontrado.']];
            $pdo->prepare('INSERT INTO notificacoes_editais
                (usuario_id,dispositivo_id,edital_id,titulo,orgao) VALUES (?,?,?,?,?)')
                ->execute([$userId,$deviceId,$editalId,$edital['titulo'],$edital['orgao']]);
            $id = (int) $pdo->lastInsertId();
            $get = $pdo->prepare('SELECT * FROM notificacoes_editais WHERE id=?');
            $get->execute([$id]);
            $notification = $get->fetch();
            $notification['id'] = $id;
            $notification['criado_em'] = mysql_iso($notification['criado_em']);
            return [201, $notification];
        }
        return [403, ['erro' => 'Acesso não permitido.']];
    } catch (InvalidArgumentException $error) {
        return [400, ['erro' => $error->getMessage()]];
    } catch (PDOException $error) {
        if ($error->getCode() === '23000') return [409, ['erro' => 'Registro duplicado ou vinculado.']];
        throw $error;
    }
}
