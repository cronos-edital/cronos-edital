/// Erros de domínio da fila de entregas e seu mapeamento para resposta HTTP.
///
/// `_dispositivoAutenticado` levanta [DispositivoNaoAutorizado] em vez de
/// `StateError`: a mensagem de um `StateError` pode carregar detalhe
/// operacional (host, conexão, SQL), e o handler genérico do servidor ecoaria
/// isso para o cliente. Tipar o erro separa "credencial recusada" de "falha
/// inesperada" e permite responder 401/404/500 sem vazar nada.
library;

import 'dart:convert';

/// A licença ativa não corresponde ao par token/código apresentado.
class DispositivoNaoAutorizado implements Exception {
  const DispositivoNaoAutorizado();
}

/// A notificação não existe ou pertence a outro dispositivo.
class NotificacaoNaoEncontrada implements Exception {
  const NotificacaoNaoEncontrada();
}

/// Resposta JSON de erro, isolada do `HttpServer` para poder ser testada.
class RespostaDeErro {
  const RespostaDeErro(this.statusCode, this.corpo);

  final int statusCode;
  final String corpo;
}

/// Mapeia uma falha da fila para status e corpo.
///
/// Regra: nada de detalhe interno. Um par de credenciais inválido é sempre
/// 401 com mensagem fixa; notificação ausente é 404; qualquer outra falha é
/// 500 genérico, porque nesse ponto a causa é do servidor e não do cliente.
RespostaDeErro respostaDeFalhaDeDispositivo(Object erro) {
  if (erro is DispositivoNaoAutorizado ||
      (erro is StateError && _eCredencialRecusada(erro.message))) {
    return RespostaDeErro(401, _jsonErro('Dispositivo não autorizado.'));
  }
  if (erro is NotificacaoNaoEncontrada) {
    return RespostaDeErro(404, _jsonErro('Notificação não encontrada.'));
  }
  return const RespostaDeErro(
    500,
    '{"erro":"Não foi possível processar a solicitação."}',
  );
}

bool _eCredencialRecusada(String mensagem) =>
    mensagem.contains('não autorizado') || mensagem.contains('não encontrada');

String _jsonErro(String mensagem) =>
    jsonEncode(<String, String>{'erro': mensagem});
