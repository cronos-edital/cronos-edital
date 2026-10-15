import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';

import 'notificacoes_editais_api.dart';
import 'registro_dispositivo.dart';

const planosPermitidos = <int?>[30, 60, 90, 365, null];

/// Repositório PostgreSQL para a licenciadora.
///
/// A URL deve usar TLS, como a `DATABASE_URL` criada pela integração Neon da
/// Vercel. O pool reduz conexões concorrentes no ambiente serverless.
class BancoLicencas {
  BancoLicencas._(this._pool);

  final Pool<void> _pool;

  static Future<BancoLicencas> conectar({required String databaseUrl}) async {
    final url = databaseUrl.trim();
    if (url.isEmpty) {
      throw ArgumentError('DATABASE_URL não foi configurada.');
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        (uri.scheme != 'postgres' && uri.scheme != 'postgresql') ||
        uri.host.isEmpty) {
      throw ArgumentError('DATABASE_URL deve ser uma URL PostgreSQL válida.');
    }
    if (uri.queryParameters['sslmode'] == 'disable') {
      throw ArgumentError('DATABASE_URL deve usar TLS.');
    }

    // Neon inclui `channel_binding`, que o driver PostgreSQL Dart ainda não
    // reconhece. TLS continua obrigatório por `sslmode=require`.
    final urlCompativel = uri
        .replace(
          queryParameters: {
            for (final entry in uri.queryParameters.entries)
              if (entry.key != 'channel_binding') entry.key: entry.value,
          },
        )
        .toString();
    final separador = urlCompativel.contains('?') ? '&' : '?';
    final pool = Pool<void>.withUrl(
      '$urlCompativel${urlCompativel.contains('max_connection_count=') ? '' : '${separador}max_connection_count=4'}'
      '${urlCompativel.contains('max_connection_age=') ? '' : '&max_connection_age=300'}'
      '${urlCompativel.contains('max_session_use=') ? '' : '&max_session_use=60'}',
    );
    final banco = BancoLicencas._(pool);
    try {
      await banco._inicializar();
      return banco;
    } on Object {
      await pool.close(force: true);
      rethrow;
    }
  }

  Future<void> _inicializar() async {
    final statements = <String>[
      '''
    CREATE TABLE IF NOT EXISTS usuarios (
      id BIGSERIAL PRIMARY KEY,
      nome TEXT NOT NULL,
      email TEXT NOT NULL UNIQUE,
      senha_hash TEXT NOT NULL,
      senha_salt TEXT NOT NULL,
      papel TEXT NOT NULL CHECK (papel IN ('ADMIN', 'USUARIO')),
      plano_dias INTEGER,
      ativo BOOLEAN NOT NULL DEFAULT TRUE,
      criado_em TIMESTAMPTZ NOT NULL
    )''',
      '''
    CREATE TABLE IF NOT EXISTS dispositivos (
      id BIGSERIAL PRIMARY KEY,
      usuario_id BIGINT NOT NULL UNIQUE REFERENCES usuarios(id),
      device_hash TEXT NOT NULL UNIQUE,
      criado_em TIMESTAMPTZ NOT NULL,
      liberado BOOLEAN NOT NULL DEFAULT FALSE
    )''',
      '''
    CREATE TABLE IF NOT EXISTS licencas (
      id BIGSERIAL PRIMARY KEY,
      usuario_id BIGINT NOT NULL REFERENCES usuarios(id),
      dispositivo_id BIGINT NOT NULL REFERENCES dispositivos(id),
      codigo TEXT NOT NULL,
      plano_dias INTEGER,
      emitido_em TIMESTAMPTZ NOT NULL,
      valido_ate TIMESTAMPTZ,
      ativa BOOLEAN NOT NULL DEFAULT TRUE
    )''',
      '''
    CREATE TABLE IF NOT EXISTS sessoes (
      token_hash TEXT PRIMARY KEY,
      usuario_id BIGINT NOT NULL REFERENCES usuarios(id),
      expira_em TIMESTAMPTZ NOT NULL
    )''',
      '''
    CREATE TABLE IF NOT EXISTS configuracoes_site (
      chave TEXT PRIMARY KEY,
      valor TEXT NOT NULL
    )''',
      '''
    CREATE TABLE IF NOT EXISTS editais (
      id TEXT PRIMARY KEY,
      titulo TEXT NOT NULL,
      orgao TEXT NOT NULL DEFAULT '',
      banca TEXT NOT NULL DEFAULT '',
      cargo TEXT NOT NULL DEFAULT '',
      ano TEXT NOT NULL DEFAULT '',
      descricao TEXT NOT NULL DEFAULT '',
      pasta TEXT NOT NULL,
      arquivo TEXT NOT NULL DEFAULT '',
      imagem TEXT NOT NULL DEFAULT '',
      premium BOOLEAN NOT NULL DEFAULT FALSE,
      criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      salario TEXT NOT NULL DEFAULT '',
      materias TEXT NOT NULL DEFAULT ''
    )''',
      "ALTER TABLE editais ADD COLUMN IF NOT EXISTS salario TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE editais ADD COLUMN IF NOT EXISTS materias TEXT NOT NULL DEFAULT ''",
      '''
    CREATE TABLE IF NOT EXISTS notificacoes_editais (
      id BIGSERIAL PRIMARY KEY,
      usuario_id BIGINT NOT NULL REFERENCES usuarios(id),
      dispositivo_id BIGINT NOT NULL REFERENCES dispositivos(id),
      edital_id TEXT NOT NULL,
      titulo TEXT NOT NULL,
      orgao TEXT NOT NULL DEFAULT '',
      criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      lido_em TIMESTAMPTZ
    )''',
      'CREATE INDEX IF NOT EXISTS sessoes_expira_em_idx ON sessoes(expira_em)',
      'CREATE INDEX IF NOT EXISTS licencas_usuario_ativa_idx ON licencas(usuario_id) WHERE ativa',
      'CREATE INDEX IF NOT EXISTS editais_premium_idx ON editais(premium)',
      'CREATE INDEX IF NOT EXISTS notificacoes_editais_dispositivo_criado_idx ON notificacoes_editais(dispositivo_id, criado_em DESC)',
      'CREATE INDEX IF NOT EXISTS notificacoes_editais_nao_lidas_idx ON notificacoes_editais(dispositivo_id) WHERE lido_em IS NULL',
      '''
    CREATE TABLE IF NOT EXISTS leads_marketing (
      id BIGSERIAL PRIMARY KEY,
      nome TEXT NOT NULL,
      email TEXT NOT NULL,
      whatsapp TEXT NOT NULL,
      origem TEXT NOT NULL DEFAULT '',
      criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )''',
      'CREATE INDEX IF NOT EXISTS leads_marketing_criado_em_idx ON leads_marketing(criado_em DESC)',
      '''
    CREATE TABLE IF NOT EXISTS editais_candidatos (
      id BIGSERIAL PRIMARY KEY,
      titulo TEXT NOT NULL,
      resumo TEXT NOT NULL DEFAULT '',
      link_fonte TEXT NOT NULL,
      fonte TEXT NOT NULL,
      publicado_em TEXT NOT NULL DEFAULT '',
      status TEXT NOT NULL DEFAULT 'pendente',
      edital_id TEXT REFERENCES editais(id),
      criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      revisado_em TIMESTAMPTZ,
      cargo TEXT NOT NULL DEFAULT '',
      salario TEXT NOT NULL DEFAULT '',
      UNIQUE (link_fonte)
    )''',
      "CREATE INDEX IF NOT EXISTS editais_candidatos_status_idx ON editais_candidatos(status, criado_em DESC)",
      "ALTER TABLE editais_candidatos ADD COLUMN IF NOT EXISTS cargo TEXT NOT NULL DEFAULT ''",
      "ALTER TABLE editais_candidatos ADD COLUMN IF NOT EXISTS salario TEXT NOT NULL DEFAULT ''",
      '''
    CREATE TABLE IF NOT EXISTS uso_premium_gratuito (
      device_code TEXT NOT NULL,
      mes_referencia TEXT NOT NULL,
      edital_id TEXT NOT NULL,
      criado_em TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      PRIMARY KEY (device_code, mes_referencia, edital_id)
    )''',
    ];
    for (final statement in statements) {
      await _pool.execute(statement);
    }
  }

  Future<void> garantirAdmin({
    required String email,
    required String senha,
  }) async {
    final existente = await _rows(
      'SELECT id FROM usuarios WHERE papel = @papel LIMIT 1',
      {'papel': 'ADMIN'},
    );
    if (existente.isNotEmpty) return;

    final credenciais = _hashSenha(senha);
    await _pool.execute(
      Sql.named('''INSERT INTO usuarios
        (nome, email, senha_hash, senha_salt, papel, criado_em)
        VALUES (@nome, @email, @hash, @salt, @papel, @criadoEm)'''),
      parameters: {
        'nome': 'Administrador',
        'email': _normalizarEmail(email),
        'hash': credenciais.hash,
        'salt': credenciais.salt,
        'papel': 'ADMIN',
        'criadoEm': DateTime.now().toUtc(),
      },
    );
  }

  Future<Map<String, Object?>?> autenticar(String email, String senha) async {
    final rows = await _rows(
      'SELECT * FROM usuarios WHERE email = @email AND ativo = TRUE LIMIT 1',
      {'email': _normalizarEmail(email)},
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    if (!_verificarSenha(
      senha,
      row['senha_salt']! as String,
      row['senha_hash']! as String,
    )) {
      return null;
    }
    return _usuario(row);
  }

  /// Cria a sessão do usuário. `duracaoHoras` vem da configuração do site e
  /// substitui o padrão de 12 horas quando informada.
  Future<String> criarSessao(int usuarioId, {int? duracaoHoras}) async {
    final token = _token(32);
    final horas = duracaoHoras == null || duracaoHoras < 1 ? 12 : duracaoHoras;
    await _pool.execute(
      Sql.named('''INSERT INTO sessoes (token_hash, usuario_id, expira_em)
        VALUES (@hash, @usuarioId, @expiraEm)'''),
      parameters: {
        'hash': _hashToken(token),
        'usuarioId': usuarioId,
        'expiraEm': DateTime.now().toUtc().add(Duration(hours: horas)),
      },
    );
    return token;
  }

  Future<Map<String, Object?>?> usuarioDaSessao(String? token) async {
    if (token == null || token.isEmpty) return null;
    final rows = await _rows(
      '''SELECT u.* FROM sessoes s JOIN usuarios u ON u.id = s.usuario_id
      WHERE s.token_hash = @hash AND s.expira_em > @agora AND u.ativo = TRUE''',
      {'hash': _hashToken(token), 'agora': DateTime.now().toUtc()},
    );
    return rows.isEmpty ? null : _usuario(rows.first);
  }

  Future<void> encerrarSessao(String? token) async {
    if (token == null || token.isEmpty) return;
    await _pool.execute(
      Sql.named('DELETE FROM sessoes WHERE token_hash = @hash'),
      parameters: {'hash': _hashToken(token)},
    );
  }

  Future<List<Map<String, Object?>>> listarUsuarios() => _rows('''
    SELECT u.id,u.nome,u.email,u.papel,u.plano_dias,u.ativo,u.criado_em,
      d.device_hash, d.liberado, l.valido_ate, l.ativa
    FROM usuarios u
    LEFT JOIN dispositivos d ON d.usuario_id = u.id
    LEFT JOIN licencas l ON l.usuario_id = u.id AND l.ativa = TRUE
    WHERE u.papel = 'USUARIO' ORDER BY u.id DESC
  ''');

  Future<Map<String, Object?>> criarUsuario({
    required String nome,
    required String email,
    required String senha,
    required int? planoDias,
  }) async {
    if (!planosPermitidos.contains(planoDias)) {
      throw ArgumentError('Plano inválido.');
    }
    final credenciais = _hashSenha(senha);
    try {
      final rows = await _rows(
        '''INSERT INTO usuarios
          (nome,email,senha_hash,senha_salt,papel,plano_dias,criado_em)
          VALUES (@nome,@email,@hash,@salt,'USUARIO',@planoDias,@criadoEm)
          RETURNING id,nome,email,papel,plano_dias,ativo,criado_em''',
        {
          'nome': nome.trim(),
          'email': _normalizarEmail(email),
          'hash': credenciais.hash,
          'salt': credenciais.salt,
          'planoDias': planoDias,
          'criadoEm': DateTime.now().toUtc(),
        },
      );
      return rows.single;
    } on ServerException catch (erro) {
      if (erro.code == '23505') {
        throw StateError('Já existe um usuário com este e-mail.');
      }
      rethrow;
    }
  }

  Future<Map<String, Object?>?> minhaLicenca(int usuarioId) async {
    final rows = await _rows(
      '''SELECT u.id,u.nome,u.email,u.plano_dias,d.device_hash,l.codigo,
        l.emitido_em,l.valido_ate,l.ativa
      FROM usuarios u
      LEFT JOIN dispositivos d ON d.usuario_id = u.id
      LEFT JOIN licencas l ON l.usuario_id = u.id AND l.ativa = TRUE
      WHERE u.id = @usuarioId''',
      {'usuarioId': usuarioId},
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> ativarUsuario(int usuarioId, bool ativo) => _pool.execute(
    Sql.named('''UPDATE usuarios SET ativo = @ativo
      WHERE id = @usuarioId AND papel = 'USUARIO' '''),
    parameters: {'ativo': ativo, 'usuarioId': usuarioId},
  );

  /// Atualiza os dados gerais de um assinante.
  ///
  /// Só `USUARIO` é editável: um administrador troca a própria senha pela área
  /// de conta, e mexer no papel de alguém por aqui abriria escalonamento de
  /// privilégio. A senha só é trocada quando informada.
  Future<Map<String, Object?>> atualizarUsuario(
    int usuarioId, {
    String? nome,
    String? email,
    String? senha,
    required int? planoDias,
    bool? ativo,
  }) async {
    if (!planosPermitidos.contains(planoDias)) {
      throw ArgumentError('Plano inválido.');
    }
    final atual = await _rows(
      '''SELECT id, nome, email, papel FROM usuarios
        WHERE id = @usuarioId FOR UPDATE''',
      {'usuarioId': usuarioId},
    );
    if (atual.isEmpty) throw StateError('Usuário não encontrado.');
    final row = atual.single;
    if (row['papel'] != 'USUARIO') {
      throw ArgumentError('Só dados de assinante podem ser editados aqui.');
    }

    final novoNome = (nome ?? row['nome']! as String).trim();
    if (novoNome.isEmpty) throw ArgumentError('Informe o nome.');
    final novoEmail = _normalizarEmail(email ?? row['email']! as String);
    if (novoEmail.isEmpty) throw ArgumentError('Informe o e-mail.');

    final credenciais = senha == null || senha.isEmpty
        ? null
        : _hashSenha(senha);
    try {
      final rows = await _rows(
        '''UPDATE usuarios SET
            nome = @nome,
            email = @email,
            plano_dias = @planoDias,
            ativo = COALESCE(@ativo, ativo)
            ${credenciais == null ? '' : ', senha_hash = @hash, senha_salt = @salt'}
          WHERE id = @usuarioId AND papel = 'USUARIO'
          RETURNING id,nome,email,papel,plano_dias,ativo,criado_em''',
        {
          'nome': novoNome,
          'email': novoEmail,
          'planoDias': planoDias,
          'ativo': ativo,
          'usuarioId': usuarioId,
          if (credenciais != null) 'hash': credenciais.hash,
          if (credenciais != null) 'salt': credenciais.salt,
        },
      );
      if (rows.isEmpty) throw StateError('Usuário não encontrado.');
      return rows.single;
    } on ServerException catch (erro) {
      if (erro.code == '23505') {
        throw StateError('Já existe um usuário com este e-mail.');
      }
      rethrow;
    }
  }

  /// Registra o aparelho do assinante.
  ///
  /// Devolve um [ResultadoRegistroDispositivo] em vez de um mapa solto para
  /// que a rota HTTP decida o status a partir do tipo de desfecho, e não de
  /// adivinhar pelo texto de uma exceção.
  Future<ResultadoRegistroDispositivo> registrarDispositivo({
    required int usuarioId,
    required String deviceCode,
  }) async {
    final codigo = validarDeviceCodeParaRegistro(deviceCode);
    return _pool.runTx((tx) async {
      final usuario = await _rowsWith(
        tx,
        "SELECT id FROM usuarios WHERE id = @usuarioId AND papel = 'USUARIO' AND ativo = TRUE FOR UPDATE",
        {'usuarioId': usuarioId},
      );
      if (usuario.isEmpty) throw StateError('Usuário não encontrado.');

      // Um código já ligado a outro assinante não pode ser reatribuído por
      // qualquer sessão: seria tomar posse do aparelho de outra pessoa. Já o
      // mesmo código do próprio usuário é idempotente, para que o app possa
      // repetir o registro a cada login.
      final existente = await _rowsWith(
        tx,
        'SELECT id, usuario_id FROM dispositivos WHERE device_hash = @codigo',
        {'codigo': codigo},
      );
      if (existente.isNotEmpty) {
        final dono = existente.single['usuario_id']! as int;
        if (dono == usuarioId) {
          return ResultadoRegistroDispositivo.proprio(codigo);
        }
        return const ResultadoRegistroDispositivo.alheio();
      }

      // O usuário já tem outro dispositivo: como `dispositivos.usuario_id` é
      // UNIQUE, um segundo vínculo violaria a restrição. Isso é recusa
      // legítima, não um registro pendente.
      final doUsuario = await _rowsWith(
        tx,
        'SELECT id FROM dispositivos WHERE usuario_id = @usuarioId',
        {'usuarioId': usuarioId},
      );
      if (doUsuario.isNotEmpty) {
        throw StateError('Esta conta já está vinculada a outro dispositivo.');
      }

      await tx.execute(
        Sql.named('''INSERT INTO dispositivos (usuario_id,device_hash,criado_em)
          VALUES (@usuarioId,@codigo,@criadoEm)'''),
        parameters: {
          'usuarioId': usuarioId,
          'codigo': codigo,
          'criadoEm': DateTime.now().toUtc(),
        },
      );
      return ResultadoRegistroDispositivo.novo(codigo);
    });
  }

  Future<Map<String, Object?>> liberarDispositivo({
    required int usuarioId,
    required Future<Map<String, Object?>> Function(String deviceCode, int? dias)
    gerar,
  }) async {
    return _pool.runTx((tx) async {
      final rows = await _rowsWith(
        tx,
        '''SELECT u.plano_dias,d.id AS dispositivo_id,d.device_hash,d.liberado
          FROM usuarios u JOIN dispositivos d ON d.usuario_id = u.id
          WHERE u.id = @usuarioId AND u.papel = 'USUARIO' AND u.ativo = TRUE
          FOR UPDATE OF d''',
        {'usuarioId': usuarioId},
      );
      if (rows.isEmpty) {
        throw StateError('Usuário ou dispositivo não encontrado.');
      }
      final row = rows.single;
      if (row['liberado']! as bool) {
        throw StateError('Este dispositivo já foi liberado.');
      }
      final dias = row['plano_dias'] as int?;
      final dados = await gerar(row['device_hash']! as String, dias);
      await tx.execute(
        Sql.named('UPDATE dispositivos SET liberado = TRUE WHERE id = @id'),
        parameters: {'id': row['dispositivo_id']},
      );
      await tx.execute(
        Sql.named(
          '''INSERT INTO licencas
          (usuario_id,dispositivo_id,codigo,plano_dias,emitido_em,valido_ate)
          VALUES (@usuarioId,@dispositivoId,@codigo,@planoDias,@emitidoEm,@validoAte)''',
        ),
        parameters: {
          'usuarioId': usuarioId,
          'dispositivoId': row['dispositivo_id'],
          'codigo': dados['codigo'],
          'planoDias': dias,
          'emitidoEm': DateTime.parse(dados['emitidoEm']! as String).toUtc(),
          'validoAte': DateTime.parse(dados['validoAte']! as String).toUtc(),
        },
      );
      return dados;
    });
  }

  Future<List<Map<String, Object?>>> _rows(
    String statement, [
    Map<String, Object?> parameters = const {},
  ]) => _rowsWith(_pool, statement, parameters);

  /// Configurações do site, em pares chave/valor. Uma linha por chave, o que
  /// evita migração de esquema a cada campo novo.
  Future<Map<String, Object?>> lerConfiguracoesSite() async {
    final rows = await _rows('SELECT chave, valor FROM configuracoes_site');
    return {for (final row in rows) row['chave']! as String: row['valor']};
  }

  Future<void> gravarConfiguracoesSite(Map<String, Object?> valores) async {
    // Um `UPSERT` por chave: `chave`/`valor` são os nomes esperados pelo SQL,
    // não as chaves da configuração.
    final statement = Sql.named('''INSERT INTO configuracoes_site (chave, valor)
      VALUES (@chave, @valor)
      ON CONFLICT (chave) DO UPDATE SET valor = EXCLUDED.valor''');
    for (final entry in valores.entries) {
      await _pool.execute(
        statement,
        parameters: {'chave': entry.key, 'valor': entry.value},
      );
    }
  }

  Future<List<Map<String, Object?>>> listarEditais({
    bool somentePremium = false,
  }) => _rows('''
        SELECT id, titulo, orgao, banca, cargo, ano, descricao, pasta, arquivo,
          imagem, premium, criado_em, salario, materias
        FROM editais
        ${somentePremium ? 'WHERE premium = TRUE' : ''}
        ORDER BY titulo
      ''');

  Future<Map<String, Object?>> salvarEdital(
    Map<String, Object?> dados, {
    required String id,
    required DateTime criadoEm,
  }) async {
    final rows = await _rows(
      '''INSERT INTO editais
        (id, titulo, orgao, banca, cargo, ano, descricao, pasta, arquivo, imagem,
          premium, criado_em, salario, materias)
        VALUES (@id,@titulo,@orgao,@banca,@cargo,@ano,@descricao,@pasta,@arquivo,
          @imagem,@premium,@criadoEm,@salario,@materias)
        ON CONFLICT (id) DO UPDATE SET
          titulo = EXCLUDED.titulo, orgao = EXCLUDED.orgao,
          banca = EXCLUDED.banca, cargo = EXCLUDED.cargo, ano = EXCLUDED.ano,
          descricao = EXCLUDED.descricao, pasta = EXCLUDED.pasta,
          arquivo = EXCLUDED.arquivo, imagem = EXCLUDED.imagem,
          premium = EXCLUDED.premium, salario = EXCLUDED.salario,
          materias = EXCLUDED.materias
        RETURNING id, titulo, orgao, banca, cargo, ano, descricao, pasta, arquivo,
          imagem, premium, criado_em, salario, materias''',
      {
        ...dados,
        'id': id,
        'criadoEm': criadoEm,
        'salario': dados['salario'] ?? '',
        'materias': dados['materias'] ?? '',
      },
    );
    return rows.single;
  }

  Future<void> excluirEdital(String id) => _pool.execute(
    Sql.named('DELETE FROM editais WHERE id = @id'),
    parameters: {'id': id},
  );

  /// Grava um cadastro vindo da landing page pública. `origem` identifica a
  /// seção do formulário, útil para medir conversão por campanha depois.
  Future<Map<String, Object?>> criarLead({
    required String nome,
    required String email,
    required String whatsapp,
    String origem = '',
  }) async {
    final rows = await _rows(
      '''INSERT INTO leads_marketing (nome, email, whatsapp, origem)
        VALUES (@nome, @email, @whatsapp, @origem)
        RETURNING id, nome, email, whatsapp, origem, criado_em''',
      {
        'nome': nome.trim(),
        'email': _normalizarEmail(email),
        'whatsapp': whatsapp.trim(),
        'origem': origem.trim(),
      },
    );
    return rows.single;
  }

  Future<List<Map<String, Object?>>> listarLeads() => _rows('''
    SELECT id, nome, email, whatsapp, origem, criado_em
    FROM leads_marketing
    ORDER BY criado_em DESC
  ''');

  /// Insere um candidato achado pelo buscador de editais. Ignora
  /// silenciosamente duplicatas pelo mesmo link_fonte (`ON CONFLICT DO
  /// NOTHING`) -- o buscador roda a cada poucas horas e vai re-achar os
  /// mesmos itens enquanto estiverem em cartaz na fonte.
  ///
  /// Também ignora um candidato com o **mesmo título**, ainda não
  /// rejeitado, capturado nos últimos 30 dias -- o buscador hoje só
  /// captura o nome do órgão como título (sem cargo), então "abre
  /// concurso" e "retifica concurso"/"prorroga concurso" do mesmo órgão
  /// chegam como notícias (e links) diferentes, mas são o mesmo concurso
  /// de verdade. Tratar como duplicata evita entrar 2x na fila e, pior,
  /// virar 2 editais distintos no catálogo se for aprovado automaticamente.
  ///
  /// Retorna o `id` do registro novo, ou `null` se foi ignorado (link já
  /// existia, ou título duplicado recente).
  Future<int?> registrarCandidatoEdital({
    required String titulo,
    required String resumo,
    required String linkFonte,
    required String fonte,
    required String publicadoEm,
    String cargo = '',
    String salario = '',
  }) async {
    final tituloNormalizado = titulo.trim();
    final duplicadoPorTitulo = await _rows(
      '''SELECT id FROM editais_candidatos
        WHERE status <> 'rejeitado'
          AND LOWER(titulo) = LOWER(@titulo)
          AND criado_em > NOW() - INTERVAL '30 days'
        LIMIT 1''',
      {'titulo': tituloNormalizado},
    );
    if (duplicadoPorTitulo.isNotEmpty) return null;

    final rows = await _rows(
      '''INSERT INTO editais_candidatos
        (titulo, resumo, link_fonte, fonte, publicado_em, cargo, salario)
        VALUES (@titulo, @resumo, @linkFonte, @fonte, @publicadoEm, @cargo,
          @salario)
        ON CONFLICT (link_fonte) DO NOTHING
        RETURNING id''',
      {
        'titulo': tituloNormalizado,
        'resumo': resumo.trim(),
        'linkFonte': linkFonte.trim(),
        'fonte': fonte,
        'publicadoEm': publicadoEm.trim(),
        'cargo': cargo.trim(),
        'salario': salario.trim(),
      },
    );
    return rows.isEmpty ? null : rows.single['id'] as int;
  }

  Future<List<Map<String, Object?>>> listarCandidatosEdital({
    String status = 'pendente',
  }) => _rows(
    '''SELECT id, titulo, resumo, link_fonte, fonte, publicado_em, status,
        criado_em, cargo, salario
      FROM editais_candidatos
      WHERE status = @status
      ORDER BY criado_em DESC''',
    {'status': status},
  );

  /// Quantos candidatos o buscador automático já capturou, agrupado por
  /// status (pendente/aprovado/rejeitado) e fonte. Usado só pra relatório
  /// administrativo -- não tem rota pública.
  Future<List<Map<String, Object?>>> estatisticasCandidatosEdital() =>
      _rows('''SELECT status, fonte, COUNT(*) AS total,
        MIN(criado_em) AS primeiro_em, MAX(criado_em) AS ultimo_em
      FROM editais_candidatos
      GROUP BY status, fonte
      ORDER BY status, total DESC''');

  /// Marca um candidato como rejeitado. Não some da tabela -- mantém
  /// histórico para o link não ser re-sugerido indefinidamente (o buscador
  /// não insere de novo porque `link_fonte` já existe).
  Future<void> rejeitarCandidatoEdital(int id) => _pool.execute(
    Sql.named('''UPDATE editais_candidatos
      SET status = 'rejeitado', revisado_em = NOW()
      WHERE id = @id'''),
    parameters: {'id': id},
  );

  /// Aprova um candidato: cria o registro em `editais` (sem arquivo/imagem
  /// ainda -- o admin completa esses campos depois pela tela de cadastro,
  /// usando o link_fonte como referência) e amarra o candidato ao edital
  /// criado para auditoria. `cargo`/`salario`/`materias` são opcionais: se
  /// omitidos, herdam o que o buscador já capturou (cargo/salario) ou ficam
  /// vazios (materias, que hoje nunca é extraído automaticamente).
  Future<Map<String, Object?>> aprovarCandidatoEdital(
    int id, {
    required String tituloFinal,
    required String orgao,
    String? cargo,
    String? salario,
    String materias = '',
  }) async {
    final candidatoRows = await _rows(
      'SELECT link_fonte, cargo, salario FROM editais_candidatos WHERE id = @id',
      {'id': id},
    );
    if (candidatoRows.isEmpty) {
      throw StateError('Candidato $id não encontrado.');
    }
    final linkFonte = candidatoRows.single['link_fonte'] as String;
    final editalId = 'candidato-$id';
    final edital = await salvarEdital(
      {
        'titulo': tituloFinal,
        'orgao': orgao,
        'banca': '',
        'cargo': cargo ?? (candidatoRows.single['cargo'] as String? ?? ''),
        'ano': DateTime.now().year,
        'descricao': 'Fonte: $linkFonte',
        'pasta': '',
        'arquivo': '',
        'imagem': '',
        'premium': true,
        'salario':
            salario ?? (candidatoRows.single['salario'] as String? ?? ''),
        'materias': materias,
      },
      id: editalId,
      criadoEm: DateTime.now().toUtc(),
    );
    await _pool.execute(
      Sql.named('''UPDATE editais_candidatos
        SET status = 'aprovado', revisado_em = NOW(), edital_id = @editalId
        WHERE id = @id'''),
      parameters: {'id': id, 'editalId': editalId},
    );
    return edital;
  }

  /// Consulta quantos editais Premium distintos este aparelho já usou da
  /// cota gratuita no mês de referência (formato `AAAA-MM`, calculado em
  /// UTC pra bater com `criado_em`).
  Future<int> contarUsoPremiumGratuito({
    required String deviceCode,
    required String mesReferencia,
  }) async {
    final rows = await _rows(
      '''SELECT COUNT(*) AS total FROM uso_premium_gratuito
        WHERE device_code = @deviceCode AND mes_referencia = @mes''',
      {'deviceCode': deviceCode, 'mes': mesReferencia},
    );
    return (rows.single['total'] as int?) ?? 0;
  }

  /// Registra o consumo de um edital Premium pela cota gratuita, se ainda
  /// houver cota disponível no mês. `ON CONFLICT DO NOTHING` torna reabrir
  /// o mesmo edital um no-op -- não consome a cota de novo.
  ///
  /// Retorna `true` quando o consumo foi permitido (cota livre ou edital já
  /// usado antes), `false` quando a cota do mês já foi esgotada.
  Future<bool> registrarUsoPremiumGratuito({
    required String deviceCode,
    required String editalId,
    required String mesReferencia,
    required int limiteMensal,
  }) async {
    final usados = await contarUsoPremiumGratuito(
      deviceCode: deviceCode,
      mesReferencia: mesReferencia,
    );
    final jaUsado = await _rows(
      '''SELECT 1 FROM uso_premium_gratuito
        WHERE device_code = @deviceCode AND mes_referencia = @mes
          AND edital_id = @editalId''',
      {'deviceCode': deviceCode, 'mes': mesReferencia, 'editalId': editalId},
    );
    if (jaUsado.isEmpty && usados >= limiteMensal) return false;

    await _pool.execute(
      Sql.named('''INSERT INTO uso_premium_gratuito
        (device_code, mes_referencia, edital_id)
        VALUES (@deviceCode, @mes, @editalId)
        ON CONFLICT (device_code, mes_referencia, edital_id) DO NOTHING'''),
      parameters: {
        'deviceCode': deviceCode,
        'mes': mesReferencia,
        'editalId': editalId,
      },
    );
    return true;
  }

  Future<List<Map<String, Object?>>> listarDestinatariosDeNotificacao() =>
      _rows('''SELECT u.id, u.nome, u.email, d.device_hash
        FROM usuarios u
        JOIN dispositivos d ON d.usuario_id = u.id AND d.liberado = TRUE
        JOIN licencas l ON l.dispositivo_id = d.id AND l.ativa = TRUE
          AND l.valido_ate > NOW()
        WHERE u.papel = 'USUARIO' AND u.ativo = TRUE
        ORDER BY u.nome''');

  Future<Map<String, Object?>> criarNotificacaoEdital({
    required int usuarioId,
    required String editalId,
    required String titulo,
    required String orgao,
  }) => _pool.runTx((tx) async {
    final rows = await _rowsWith(
      tx,
      '''INSERT INTO notificacoes_editais
        (usuario_id, dispositivo_id, edital_id, titulo, orgao)
        SELECT u.id, d.id, @editalId, @titulo, @orgao
        FROM usuarios u
        JOIN dispositivos d ON d.usuario_id = u.id AND d.liberado = TRUE
        JOIN licencas l ON l.dispositivo_id = d.id AND l.ativa = TRUE
          AND l.valido_ate > NOW()
        WHERE u.id = @usuarioId AND u.papel = 'USUARIO' AND u.ativo = TRUE
        RETURNING id, edital_id, titulo, orgao, criado_em, lido_em''',
      {
        'usuarioId': usuarioId,
        'editalId': editalId,
        'titulo': titulo,
        'orgao': orgao,
      },
    );
    if (rows.isEmpty) throw StateError('Assinante não está elegível.');
    return rows.single;
  });

  Future<Map<String, Object?>> caixaDeNotificacoes({
    required String deviceCode,
    required String licenseToken,
  }) async {
    final dispositivo = await _dispositivoAutenticado(deviceCode, licenseToken);
    final items = await _rows(
      '''SELECT id, edital_id, titulo, orgao, criado_em, lido_em
        FROM notificacoes_editais
        WHERE dispositivo_id = @dispositivoId
        ORDER BY criado_em DESC''',
      {'dispositivoId': dispositivo['id']},
    );
    return {
      'items': items,
      'unreadCount': items.where((item) => item['lido_em'] == null).length,
    };
  }

  Future<Map<String, Object?>> marcarNotificacaoComoLida({
    required int notificationId,
    required String deviceCode,
    required String licenseToken,
  }) async {
    final dispositivo = await _dispositivoAutenticado(deviceCode, licenseToken);
    final rows = await _rows(
      '''UPDATE notificacoes_editais SET lido_em = COALESCE(lido_em, NOW())
        WHERE id = @notificationId AND dispositivo_id = @dispositivoId
        RETURNING id, edital_id, titulo, orgao, criado_em, lido_em''',
      {'notificationId': notificationId, 'dispositivoId': dispositivo['id']},
    );
    if (rows.isEmpty) throw const NotificacaoNaoEncontrada();
    return rows.single;
  }

  Future<Map<String, Object?>> _dispositivoAutenticado(
    String deviceCode,
    String licenseToken,
  ) async {
    final rows = await _rows(
      '''SELECT d.id FROM dispositivos d
        JOIN licencas l ON l.dispositivo_id = d.id
        WHERE d.device_hash = @deviceCode AND l.codigo = @licenseToken
          AND l.ativa = TRUE AND l.valido_ate > NOW()''',
      {
        'deviceCode': deviceCode.trim().toUpperCase(),
        'licenseToken': licenseToken.trim(),
      },
    );
    if (rows.isEmpty) throw const DispositivoNaoAutorizado();
    return rows.single;
  }

  Future<List<Map<String, Object?>>> _rowsWith(
    Session executor,
    String statement, [
    Map<String, Object?> parameters = const {},
  ]) async {
    final result = await executor.execute(
      parameters.isEmpty ? statement : Sql.named(statement),
      parameters: parameters.isEmpty ? null : parameters,
    );
    return result.map((row) => linhaLicencasJson(row.toColumnMap())).toList();
  }

  Map<String, Object?> _usuario(Map<String, Object?> row) => {
    'id': row['id'],
    'nome': row['nome'],
    'email': row['email'],
    'papel': row['papel'],
    'planoDias': row['plano_dias'],
  };

  Future<void> close() => _pool.close();
}

/// Converte `TIMESTAMPTZ` em texto ISO-8601. `jsonEncode` não aceita
/// `DateTime`, então toda linha destinada ao JSON da API precisa disso.
Map<String, Object?> linhaLicencasJson(Map<String, Object?> row) => {
  for (final entry in row.entries)
    entry.key: entry.value is DateTime
        ? (entry.value! as DateTime).toUtc().toIso8601String()
        : entry.value,
};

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
  final atual = base64Url.encode(value);
  if (atual.length != esperado.length) return false;
  var diferenca = 0;
  for (var i = 0; i < atual.length; i++) {
    diferenca |= atual.codeUnitAt(i) ^ esperado.codeUnitAt(i);
  }
  return diferenca == 0;
}

String _hashToken(String token) =>
    sha256.convert(utf8.encode(token)).toString();

String _token(int bytes) {
  final random = Random.secure();
  return base64Url.encode(
    List<int>.generate(bytes, (_) => random.nextInt(256)),
  );
}

String _normalizarEmail(String email) => email.trim().toLowerCase();
