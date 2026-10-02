import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import 'licenca_generator.dart';

const planosPermitidos = <int?>[30, 60, 90, 365, null];

class BancoLicencas {
  BancoLicencas(String caminho) : _db = sqlite3.open(caminho) {
    _db.execute('PRAGMA foreign_keys = ON;');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS usuarios (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        email TEXT NOT NULL UNIQUE,
        senha_hash TEXT NOT NULL,
        senha_salt TEXT NOT NULL,
        papel TEXT NOT NULL CHECK (papel IN ('ADMIN', 'USUARIO')),
        plano_dias INTEGER,
        ativo INTEGER NOT NULL DEFAULT 1,
        criado_em TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS dispositivos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        usuario_id INTEGER NOT NULL UNIQUE,
        device_hash TEXT NOT NULL UNIQUE,
        criado_em TEXT NOT NULL,
        liberado INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (usuario_id) REFERENCES usuarios(id)
      );
      CREATE TABLE IF NOT EXISTS licencas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        usuario_id INTEGER NOT NULL,
        dispositivo_id INTEGER NOT NULL,
        codigo TEXT NOT NULL,
        plano_dias INTEGER,
        emitido_em TEXT NOT NULL,
        valido_ate TEXT,
        ativa INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (usuario_id) REFERENCES usuarios(id),
        FOREIGN KEY (dispositivo_id) REFERENCES dispositivos(id)
      );
      CREATE TABLE IF NOT EXISTS sessoes (
        token_hash TEXT PRIMARY KEY,
        usuario_id INTEGER NOT NULL,
        expira_em TEXT NOT NULL,
        FOREIGN KEY (usuario_id) REFERENCES usuarios(id)
      );
    ''');
  }

  final Database _db;

  void garantirAdmin({required String email, required String senha}) {
    final existente = _db.select(
      'SELECT id FROM usuarios WHERE papel = ? LIMIT 1',
      ['ADMIN'],
    );
    if (existente.isEmpty) {
      final credenciais = _hashSenha(senha);
      _db.execute(
        '''INSERT INTO usuarios
        (nome, email, senha_hash, senha_salt, papel, criado_em)
        VALUES (?, ?, ?, ?, 'ADMIN', ?)''',
        [
          'Administrador',
          _normalizarEmail(email),
          credenciais.hash,
          credenciais.salt,
          DateTime.now().toUtc().toIso8601String(),
        ],
      );
    }
  }

  Map<String, Object?>? autenticar(String email, String senha) {
    final rows = _db.select(
      'SELECT * FROM usuarios WHERE email = ? AND ativo = 1 LIMIT 1',
      [_normalizarEmail(email)],
    );
    if (rows.isEmpty) {
      return null;
    }
    final row = rows.first;
    if (!_verificarSenha(
      senha,
      row['senha_salt'] as String,
      row['senha_hash'] as String,
    )) {
      return null;
    }
    return _usuario(row);
  }

  String criarSessao(int usuarioId) {
    final token = _token(32);
    final hash = sha256.convert(utf8.encode(token)).toString();
    final expira = DateTime.now().toUtc().add(const Duration(hours: 12));
    _db.execute(
      'INSERT INTO sessoes (token_hash, usuario_id, expira_em) VALUES (?, ?, ?)',
      [hash, usuarioId, expira.toIso8601String()],
    );
    return token;
  }

  Map<String, Object?>? usuarioDaSessao(String? token) {
    if (token == null || token.isEmpty) {
      return null;
    }
    final hash = sha256.convert(utf8.encode(token)).toString();
    final rows = _db.select(
      '''SELECT u.* FROM sessoes s JOIN usuarios u ON u.id = s.usuario_id
      WHERE s.token_hash = ? AND s.expira_em > ? AND u.ativo = 1''',
      [hash, DateTime.now().toUtc().toIso8601String()],
    );
    return rows.isEmpty ? null : _usuario(rows.first);
  }

  void encerrarSessao(String? token) {
    if (token == null) return;
    _db.execute('DELETE FROM sessoes WHERE token_hash = ?', [
      sha256.convert(utf8.encode(token)).toString(),
    ]);
  }

  List<Map<String, Object?>> listarUsuarios() => _db
      .select(
        '''SELECT u.id,u.nome,u.email,u.papel,u.plano_dias,u.ativo,u.criado_em,
      d.device_hash, d.liberado, l.valido_ate, l.ativa FROM usuarios u LEFT JOIN dispositivos d ON d.usuario_id=u.id
      LEFT JOIN licencas l ON l.usuario_id=u.id AND l.ativa=1 WHERE u.papel='USUARIO' ORDER BY u.id DESC''',
      )
      .map(_mapRow)
      .toList();

  Map<String, Object?> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required int? planoDias,
  }) {
    if (!planosPermitidos.contains(planoDias)) {
      throw ArgumentError('Plano inválido.');
    }
    final credenciais = _hashSenha(senha);
    _db.execute(
      '''INSERT INTO usuarios (nome,email,senha_hash,senha_salt,papel,plano_dias,criado_em)
      VALUES (?, ?, ?, ?, 'USUARIO', ?, ?)''',
      [
        nome.trim(),
        _normalizarEmail(email),
        credenciais.hash,
        credenciais.salt,
        planoDias,
        DateTime.now().toUtc().toIso8601String(),
      ],
    );
    return _mapRow(
      _db
          .select(
            'SELECT id,nome,email,papel,plano_dias,ativo,criado_em FROM usuarios WHERE id=last_insert_rowid()',
          )
          .first,
    );
  }

  Map<String, Object?>? minhaLicenca(int usuarioId) {
    final rows = _db.select(
      '''SELECT u.id,u.nome,u.email,u.plano_dias,d.device_hash,l.codigo,l.emitido_em,l.valido_ate,l.ativa
      FROM usuarios u LEFT JOIN dispositivos d ON d.usuario_id=u.id LEFT JOIN licencas l ON l.usuario_id=u.id AND l.ativa=1
      WHERE u.id=?''',
      [usuarioId],
    );
    return rows.isEmpty ? null : _mapRow(rows.first);
  }

  void ativarUsuario(int usuarioId, bool ativo) => _db.execute(
    'UPDATE usuarios SET ativo=? WHERE id=? AND papel=\'USUARIO\'',
    [ativo ? 1 : 0, usuarioId],
  );

  Future<Map<String, Object?>> registrarDispositivo({
    required int usuarioId,
    required String deviceCode,
  }) async {
    final usuario = _db.select(
      "SELECT id FROM usuarios WHERE id=? AND papel='USUARIO' AND ativo=1",
      [usuarioId],
    );
    if (usuario.isEmpty) {
      throw StateError('Usuário não encontrado.');
    }
    if (_db.select('SELECT id FROM dispositivos WHERE usuario_id=?', [
      usuarioId,
    ]).isNotEmpty) {
      throw StateError('Este usuário já possui um dispositivo registrado.');
    }
    final codigo = deviceCode.trim().toUpperCase();
    if (!kDeviceCodeRegExp.hasMatch(codigo)) {
      throw ArgumentError(
        'Código do dispositivo inválido. Use o código exibido na tela de licença do aplicativo.',
      );
    }
    if (_db.select('SELECT id FROM dispositivos WHERE device_hash=?', [
      codigo,
    ]).isNotEmpty) {
      throw StateError('Este dispositivo já está vinculado a outro usuário.');
    }
    _db.execute(
      'INSERT INTO dispositivos (usuario_id,device_hash,criado_em) VALUES (?,?,?)',
      [usuarioId, codigo, DateTime.now().toUtc().toIso8601String()],
    );
    return {'deviceCode': codigo, 'status': 'pendente'};
  }

  Future<Map<String, Object?>> liberarDispositivo({
    required int usuarioId,
    required Future<Map<String, Object?>> Function(String deviceCode, int? dias)
    gerar,
  }) async {
    final rows = _db.select(
      """SELECT u.plano_dias,d.device_hash,d.liberado FROM usuarios u JOIN dispositivos d ON d.usuario_id=u.id
      WHERE u.id=? AND u.papel='USUARIO' AND u.ativo=1""",
      [usuarioId],
    );
    if (rows.isEmpty) {
      throw StateError('Usuário ou dispositivo não encontrado.');
    }
    final row = rows.first;
    if ((row['liberado'] as int) == 1) {
      throw StateError('Este dispositivo já foi liberado.');
    }
    final dados = await gerar(
      row['device_hash'] as String,
      row['plano_dias'] as int?,
    );
    final dispositivoId = _db.select(
      'SELECT id FROM dispositivos WHERE usuario_id=?',
      [usuarioId],
    ).first['id'];
    _db.execute('UPDATE dispositivos SET liberado=1 WHERE usuario_id=?', [
      usuarioId,
    ]);
    _db.execute(
      """INSERT INTO licencas (usuario_id,dispositivo_id,codigo,plano_dias,emitido_em,valido_ate)
      VALUES (?,?,?,?,?,?)""",
      [
        usuarioId,
        dispositivoId,
        dados['codigo'],
        row['plano_dias'],
        dados['emitidoEm'],
        dados['validoAte'],
      ],
    );
    return dados;
  }

  Map<String, Object?> _usuario(Row row) => {
    'id': row['id'],
    'nome': row['nome'],
    'email': row['email'],
    'papel': row['papel'],
    'planoDias': row['plano_dias'],
  };
  Map<String, Object?> _mapRow(Row row) => {
    for (final key in row.keys) key: row[key],
  };
  void close() => _db.close();
}

class _Credenciais {
  const _Credenciais(this.hash, this.salt);
  final String hash;
  final String salt;
}

_Credenciais _hashSenha(String senha) {
  if (senha.length < 8) {
    throw ArgumentError('A senha deve ter pelo menos 8 caracteres.');
  }
  final salt = _token(16);
  var value = utf8.encode('$salt:$senha');
  for (var i = 0; i < 120000; i++) {
    value = Uint8List.fromList(sha256.convert(value).bytes);
  }
  return _Credenciais(base64Url.encode(value), salt);
}

bool _verificarSenha(String senha, String salt, String esperado) {
  var value = utf8.encode('$salt:$senha');
  for (var i = 0; i < 120000; i++) {
    value = Uint8List.fromList(sha256.convert(value).bytes);
  }
  return base64Url.encode(value) == esperado;
}

String _token(int bytes) {
  final random = Random.secure();
  return base64Url.encode(
    List<int>.generate(bytes, (_) => random.nextInt(256)),
  );
}

String _normalizarEmail(String email) => email.trim().toLowerCase();
