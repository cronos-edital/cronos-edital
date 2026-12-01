import 'dart:convert';

import 'package:http/http.dart' as http;

import 'assinante_service.dart' show kPainelAssinanteUrl;
import 'offline_license.dart';

/// Erro com mensagem pronta para exibir ao usuário.
class ErroPremiumServidor implements Exception {
  const ErroPremiumServidor(this.mensagem);

  final String mensagem;

  @override
  String toString() => mensagem;
}

/// Chamadas aos recursos Premium que dependem do servidor (#35 e #38).
///
/// O servidor confere a licença pelo token; sem licença ativada por código
/// neste aparelho a chamada nem é feita.
class PremiumServidor {
  PremiumServidor({http.Client? client, Future<String?> Function()? token})
    : _client = client ?? http.Client(),
      _token = token ?? OfflineLicenseService.instance.activeToken;

  final http.Client _client;
  final Future<String?> Function() _token;

  static const _cabecalhos = {'Content-Type': 'application/json'};

  /// Diz se o recurso está ligado no servidor. Qualquer falha conta como não.
  Future<bool> disponivel(String caminho, String campo) async {
    try {
      final resposta = await _client
          .get(Uri.parse('$kPainelAssinanteUrl$caminho'))
          .timeout(const Duration(seconds: 8));
      if (resposta.statusCode != 200) return false;
      final corpo = jsonDecode(utf8.decode(resposta.bodyBytes));
      return corpo is Map && corpo[campo] == true;
    } on Exception {
      return false;
    }
  }

  Future<Map<String, dynamic>> enviar(
    String caminho,
    Map<String, dynamic> dados, {
    bool comLicenca = true,
    Duration tempo = const Duration(seconds: 15),
  }) async {
    final corpo = Map<String, dynamic>.from(dados);
    if (comLicenca) {
      final token = await _token();
      if (token == null) {
        throw const ErroPremiumServidor(
          'Este recurso exige o Premium ativado por código de licença '
          'neste aparelho.',
        );
      }
      corpo['token'] = token;
    }
    final http.Response resposta;
    final dynamic retorno;
    try {
      resposta = await _client
          .post(
            Uri.parse('$kPainelAssinanteUrl$caminho'),
            headers: _cabecalhos,
            body: jsonEncode(corpo),
          )
          .timeout(tempo);
      retorno = jsonDecode(utf8.decode(resposta.bodyBytes));
    } on Exception {
      throw const ErroPremiumServidor(
        'Sem resposta do servidor. Verifique a internet e tente de novo.',
      );
    }
    if (resposta.statusCode == 200 && retorno is Map<String, dynamic>) {
      return retorno;
    }
    final mensagem = retorno is Map ? retorno['erro'] : null;
    throw ErroPremiumServidor(
      mensagem is String ? mensagem : 'Serviço indisponível no momento.',
    );
  }
}
