import 'dart:convert';

import 'package:ferramenta_gerar_licenca/notificacoes_editais_api.dart';
import 'package:test/test.dart';

void main() {
  group('falha de autenticação do dispositivo', () {
    test('credencial recusada responde 401 sem detalhe do banco', () {
      for (final erro in <Object>[
        const DispositivoNaoAutorizado(),
        // O banco legado ainda pode lançar StateError; o mapeamento continua
        // tratando a recusa como 401 em vez de 409 com a mensagem crua.
        StateError('dispositivo não autorizado em 10.0.0.5:5432'),
      ]) {
        final resposta = respostaDeFalhaDeDispositivo(erro);

        expect(resposta.statusCode, 401);
        expect(resposta.corpo, isNot(contains('10.0.0.5')));
        expect(resposta.corpo, isNot(contains('5432')));
        expect(jsonDecode(resposta.corpo), <String, Object>{
          'erro': 'Dispositivo não autorizado.',
        });
      }
    });

    test('notificação ausente responde 404 sem revelar existência alheia', () {
      final resposta = respostaDeFalhaDeDispositivo(
        const NotificacaoNaoEncontrada(),
      );

      expect(resposta.statusCode, 404);
      expect(jsonDecode(resposta.corpo), <String, Object>{
        'erro': 'Notificação não encontrada.',
      });
    });

    test('falha inesperada responde 500 sem expor a mensagem original', () {
      final resposta = respostaDeFalhaDeDispositivo(
        StateError('connection to host 10.0.0.5 refused'),
      );

      expect(resposta.statusCode, 500);
      expect(resposta.corpo, isNot(contains('10.0.0.5')));
      expect(resposta.corpo, isNot(contains('refused')));
      expect(jsonDecode(resposta.corpo), <String, Object>{
        'erro': 'Não foi possível processar a solicitação.',
      });
    });
  });
}
