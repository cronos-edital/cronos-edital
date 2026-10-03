import 'banco_licencas.dart';
import 'catalogo_premium.dart';

/// Token usado na lista `planos_ativos` para o plano sem prazo.
///
/// Uma posição vazia seria ambígua entre "vitalício" e ruído de serialização,
/// então o vitalício tem nome próprio.
const String kTokenVitalicio = 'vitalicio';

/// Prefixo da origem oficial usada como valor padrão do catálogo.
/// `kCaminhoOrigemPremium` já termina em barra, então não se duplica.
const String kOrigemCatalogoPadrao =
    'https://$kHostOrigemPremium$kCaminhoOrigemPremium';

/// Configurações operacionais do site, editáveis pelo administrador.
///
/// Tudo aqui é dado de apresentação e de regra de negócio simples; nada
/// sensível. A chave de assinatura, a senha do administrador e a conexão com o
/// banco continuam sendo segredos de ambiente e nunca passam por aqui.
class ConfiguracoesSite {
  const ConfiguracoesSite({
    required this.nomeSite,
    required this.descricao,
    required this.contatoEmail,
    required this.whatsapp,
    required this.rodape,
    required this.aviso,
    required this.catalogoUrl,
    required this.planosAtivos,
    required this.diasPadraoPlano,
    required this.tempoSessaoHoras,
    required this.liberacaoAutomatica,
    required this.manutencao,
    required this.permitirAutoCadastro,
  });

  /// Nomes das colunas, usados para ler e gravar no PostgreSQL.
  static const List<String> chaves = [
    'nome_site',
    'descricao',
    'contato_email',
    'whatsapp',
    'rodape',
    'aviso',
    'catalogo_url',
    'planos_ativos',
    'dias_padrao_plano',
    'tempo_sessao_horas',
    'liberacao_automatica',
    'manutencao',
    'permitir_auto_cadastro',
  ];

  /// Mapa pronto para gravar, com as chaves normalizadas para o banco.
  Map<String, Object?> paraMapa() => configSiteParaMapa(this);

  static final ConfiguracoesSite _padrao = ConfiguracoesSite(
    nomeSite: 'Cronos Edital',
    descricao: 'Concursos públicos com foco em editais e estudos.',
    contatoEmail: 'contato@cronosedital.app',
    whatsapp: '',
    rodape: 'Licenciamento seguro · Dados em PostgreSQL gerenciado',
    aviso: '',
    catalogoUrl: '${kOrigemCatalogoPadrao}catalog.json',
    planosAtivos: planosPermitidos,
    diasPadraoPlano: 30,
    tempoSessaoHoras: 12,
    liberacaoAutomatica: false,
    manutencao: false,
    permitirAutoCadastro: false,
  );

  /// Configuração usada enquanto nada foi salvo no banco.
  static ConfiguracoesSite padrao() => _padrao;

  /// Lê do banco. Campo ausente ou vazio cai no padrão; valor inválido é erro,
  /// para que uma configuração corrompida não seja silenciosamente aceita.
  factory ConfiguracoesSite.fromMap(Map<String, Object?> linha) {
    final padrao = _padrao;
    final catalogo = _catalogoOuPadrao(
      _texto(linha, 'catalogo_url', padrao.catalogoUrl),
    );
    return ConfiguracoesSite(
      nomeSite: _texto(linha, 'nome_site', padrao.nomeSite, max: 120),
      descricao: _texto(linha, 'descricao', padrao.descricao, max: 400),
      contatoEmail: _email(linha, 'contato_email', padrao.contatoEmail),
      whatsapp: _texto(linha, 'whatsapp', padrao.whatsapp, max: 40),
      rodape: _texto(linha, 'rodape', padrao.rodape, max: 200),
      aviso: _texto(linha, 'aviso', padrao.aviso, max: 500),
      catalogoUrl: catalogo,
      planosAtivos: _planos(linha, padrao.planosAtivos),
      diasPadraoPlano: _planoUnico(
        linha,
        'dias_padrao_plano',
        padrao.diasPadraoPlano,
      ),
      tempoSessaoHoras: _sessao(linha, padrao.tempoSessaoHoras),
      liberacaoAutomatica: _booleano(
        linha,
        'liberacao_automatica',
        padrao.liberacaoAutomatica,
      ),
      manutencao: _booleano(linha, 'manutencao', padrao.manutencao),
      permitirAutoCadastro: _booleano(
        linha,
        'permitir_auto_cadastro',
        padrao.permitirAutoCadastro,
      ),
    );
  }

  final String nomeSite;
  final String descricao;
  final String contatoEmail;
  final String whatsapp;
  final String rodape;
  final String aviso;
  final String catalogoUrl;

  /// Planos que o administrador pode oferecer ao cadastrar um usuário.
  final List<int?> planosAtivos;
  final int? diasPadraoPlano;
  final int tempoSessaoHoras;
  final bool liberacaoAutomatica;
  final bool manutencao;
  final bool permitirAutoCadastro;

  /// Origem do catálogo que a configuração pode sobrescrever. Mesmo com valor
  /// configurado, a origem precisa continuar sendo a oficial: mudar o host é uma
  /// mudança de segurança do aplicativo, não uma configuração do painel.
  static String _catalogoOuPadrao(String valor) {
    final limpo = valor.trim();
    if (limpo.isEmpty) return kOrigemCatalogoPadrao;
    final uri = Uri.tryParse(limpo);
    if (uri == null || uri.scheme != 'https' || !_origemOficialPermitida(uri)) {
      throw ArgumentError(
        'A URL do catálogo deve ser HTTPS na origem oficial de editais.',
      );
    }
    // `kCaminhoOrigemPremium` já termina em barra, então concatenar gerava
    // `main//catalog.json`. `Uri.path` não colapsa barra dupla, então
    // normalizamos aqui.
    final caminho = uri.path.replaceAll(RegExp('/{2,}'), '/');
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      path: caminho,
      query: uri.hasQuery ? uri.query : null,
    ).toString();
  }

  static bool _origemOficialPermitida(Uri uri) =>
      uri.host == kHostOrigemPremium &&
      uri.path.startsWith(kCaminhoOrigemPremium);

  static String _texto(
    Map<String, Object?> linha,
    String chave,
    String padrao, {
    int max = 2000,
  }) {
    final valor = (linha[chave] ?? '').toString().trim();
    if (valor.isEmpty) return padrao;
    if (valor.length > max) {
      throw ArgumentError('O campo $chave excede $max caracteres.');
    }
    return valor;
  }

  static String _email(
    Map<String, Object?> linha,
    String chave,
    String padrao,
  ) {
    final valor = _texto(linha, chave, padrao, max: 160).trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(valor)) {
      throw ArgumentError('O e-mail de contato é inválido.');
    }
    return valor;
  }

  static List<int?> _planos(Map<String, Object?> linha, List<int?> padrao) {
    final bruto = (linha['planos_ativos'] ?? '').toString().trim();
    if (bruto.isEmpty) return List<int?>.from(padrao);
    final partes = bruto.split(',').map((parte) => parte.trim()).toList();
    if (partes.isEmpty || partes.every((parte) => parte.isEmpty)) {
      throw ArgumentError('Selecione ao menos um plano.');
    }
    final planos = partes
        .map(
          (parte) => parte.isEmpty || parte == kTokenVitalicio
              ? null
              : int.tryParse(parte),
        )
        .toList();
    if (planos.any((plano) => !planosPermitidos.contains(plano))) {
      throw ArgumentError('Há um plano fora da lista permitida.');
    }
    return planos;
  }

  static int? _planoUnico(
    Map<String, Object?> linha,
    String chave,
    int? padrao,
  ) {
    final bruto = (linha[chave] ?? '').toString().trim();
    if (bruto.isEmpty) return padrao;
    if (bruto == kTokenVitalicio) return null;
    final valor = int.tryParse(bruto);
    if (valor == null || !planosPermitidos.contains(valor)) {
      throw ArgumentError('O plano padrão é inválido.');
    }
    return valor;
  }

  static int _sessao(Map<String, Object?> linha, int padrao) {
    final bruto = (linha['tempo_sessao_horas'] ?? '').toString().trim();
    if (bruto.isEmpty) return padrao;
    final valor = int.tryParse(bruto);
    if (valor == null || valor < 1 || valor > 168) {
      throw ArgumentError(
        'A duração da sessão deve ficar entre 1 e 168 horas.',
      );
    }
    return valor;
  }

  static bool _booleano(Map<String, Object?> linha, String chave, bool padrao) {
    final bruto = (linha[chave] ?? '').toString().trim().toLowerCase();
    if (bruto.isEmpty) return padrao;
    if (bruto == 'true' || bruto == 't' || bruto == '1') return true;
    if (bruto == 'false' || bruto == 'f' || bruto == '0') return false;
    throw ArgumentError('O campo $chave deve ser verdadeiro ou falso.');
  }
}

/// Mapa pronto para gravar, com as chaves já normalizadas para o banco.
Map<String, Object?> configSiteParaMapa(ConfiguracoesSite configuracoes) => {
  'nome_site': configuracoes.nomeSite,
  'descricao': configuracoes.descricao,
  'contato_email': configuracoes.contatoEmail,
  'whatsapp': configuracoes.whatsapp,
  'rodape': configuracoes.rodape,
  'aviso': configuracoes.aviso,
  'catalogo_url': configuracoes.catalogoUrl,
  'planos_ativos': configuracoes.planosAtivos
      .map((plano) => plano?.toString() ?? kTokenVitalicio)
      .join(','),
  'dias_padrao_plano':
      configuracoes.diasPadraoPlano?.toString() ?? kTokenVitalicio,
  'tempo_sessao_horas': configuracoes.tempoSessaoHoras.toString(),
  'liberacao_automatica': configuracoes.liberacaoAutomatica ? 'true' : 'false',
  'manutencao': configuracoes.manutencao ? 'true' : 'false',
  'permitir_auto_cadastro': configuracoes.permitirAutoCadastro
      ? 'true'
      : 'false',
};
