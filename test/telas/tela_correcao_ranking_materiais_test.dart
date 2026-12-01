import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/domain/models/sessao.dart';
import 'package:tracker_editais/domain/models/simulado.dart';
import 'package:tracker_editais/servicos/materiais_premium_service.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';
import 'package:tracker_editais/servicos/premium_servidor.dart';
import 'package:tracker_editais/servicos/ranking_service.dart';
import 'package:tracker_editais/telas/tela_correcao_discursiva.dart';
import 'package:tracker_editais/telas/tela_materiais.dart';
import 'package:tracker_editais/telas/tela_ranking.dart';

http.Response _json(Object corpo, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(corpo)),
  status,
  headers: {'content-type': 'application/json'},
);

PremiumServidor _servidor(
  Future<http.Response> Function(http.Request) responder, {
  String? token = 'token-de-teste',
}) => PremiumServidor(client: MockClient(responder), token: () async => token);

Future<void> _tocar(WidgetTester tester, String texto) async {
  await tester.scrollUntilVisible(
    find.text(texto),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.text(texto));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    PremiumGate.instance.resetForTests();
    await PremiumGate.instance.setPremium(true);
  });

  group('correção de discursiva (#35)', () {
    Future<void> preencher(WidgetTester tester) async {
      final campos = find.byType(TextField);
      await tester.enterText(campos.at(0), 'Explique a legalidade estrita.');
      await tester.enterText(campos.at(1), 'A administração segue a lei. ' * 3);
      await _tocar(tester, 'Enviar para correção');
    }

    testWidgets('envia e mostra a estimativa com o aviso', (tester) async {
      Map<String, dynamic>? enviado;
      await tester.pumpWidget(
        MaterialApp(
          home: TelaCorrecaoDiscursiva(
            servidor: _servidor((pedido) async {
              enviado = jsonDecode(pedido.body) as Map<String, dynamic>;
              return _json({
                'nota': 7.5,
                'resumo': 'Resposta consistente.',
                'pontosFortes': ['Clareza'],
                'melhorias': ['Citar o artigo 37'],
                'restantes': 9,
              });
            }),
          ),
        ),
      );
      expect(find.text(kAvisoCorrecaoIa), findsOneWidget);
      await preencher(tester);
      await tester.scrollUntilVisible(
        find.text('Correções restantes neste mês: 9'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('• Citar o artigo 37'), findsOneWidget);
      expect(enviado?['token'], 'token-de-teste');
    });

    testWidgets('mostra o motivo quando o limite acaba', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TelaCorrecaoDiscursiva(
            servidor: _servidor(
              (_) async => _json({'erro': 'Limite mensal atingido.'}, 429),
            ),
          ),
        ),
      );
      await preencher(tester);
      expect(find.text('Limite mensal atingido.'), findsOneWidget);
    });

    testWidgets('sem Premium não há formulário', (tester) async {
      await PremiumGate.instance.setPremium(false);
      await tester.pumpWidget(
        const MaterialApp(home: TelaCorrecaoDiscursiva()),
      );
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Assinar Premium'), findsOneWidget);
    });
  });

  test('sem licença por código nada é enviado', () async {
    var chamadas = 0;
    final servidor = _servidor((_) async {
      chamadas++;
      return _json({});
    }, token: null);
    await expectLater(
      servidor.enviar('/api/premium/correcao', {}),
      throwsA(isA<ErroPremiumServidor>()),
    );
    expect(chamadas, 0);
  });

  test('recurso desligado ou erro de rede conta como indisponível', () async {
    Future<bool> consultar(http.Response resposta) => _servidor(
      (_) async => resposta,
    ).disponivel('/api/premium/ranking', 'habilitado');
    expect(await consultar(_json({'habilitado': true})), isTrue);
    expect(await consultar(_json({'habilitado': false})), isFalse);
    expect(await consultar(http.Response('não é JSON', 200)), isFalse);
    expect(await consultar(_json({}, 404)), isFalse);
  });

  group('ranking (#38)', () {
    test('soma só o concurso e a semana corrente', () {
      Sessao sessao(String concurso, String data, int segundos) => Sessao(
        id: '$concurso$data',
        concursoId: concurso,
        data: data,
        duracaoSegundos: segundos,
      );
      Simulado simulado(DateTime data, int acertos, int total) => Simulado(
        id: '$data',
        concursoId: 'trf',
        nome: 'S',
        criadoEm: data,
        notaGeral: 50,
        extras: {'acertos': acertos, 'total': total},
      );
      final metricas = calcularMetricasSemanais(
        concursoId: 'trf',
        // Terça-feira 1º/12/2026: a semana vai de 30/11 a 6/12.
        agora: DateTime.utc(2026, 12, 1, 15),
        sessoes: [
          sessao('trf', '2026-11-30', 600),
          sessao('trf', '2026-11-29', 600),
          sessao('inss', '2026-12-01', 600),
        ],
        simulados: [
          simulado(DateTime(2026, 12, 6), 8, 10),
          simulado(DateTime(2026, 12, 7), 5, 10),
        ],
      );
      expect(
        [metricas.minutos, metricas.acertos, metricas.questoes],
        [10, 8, 10],
      );
    });

    testWidgets('começa desligado, exige consentimento e apaga ao sair', (
      tester,
    ) async {
      final pedidos = <MapEntry<String, Map<String, dynamic>>>[];
      await tester.pumpWidget(
        MaterialApp(
          home: TelaRanking(
            concursoId: 'trf',
            metricas: (_) async =>
                const MetricasSemanais(minutos: 10, acertos: 8, questoes: 10),
            servidor: _servidor((pedido) async {
              pedidos.add(
                MapEntry(
                  pedido.url.path,
                  jsonDecode(pedido.body) as Map<String, dynamic>,
                ),
              );
              return _json({
                'participantes': 1,
                'minimo': 10,
                'posicoes': [],
                'apagados': 1,
              });
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(pedidos, isEmpty);
      await tester.enterText(find.byType(TextField), 'Coruja');
      await _tocar(tester, 'Participar do ranking');
      expect(pedidos, isEmpty, reason: 'sem as duas confirmações');
      await _tocar(tester, 'Tenho 18 anos ou mais');
      await _tocar(tester, 'Concordo em enviar os dados acima');
      await _tocar(tester, 'Participar do ranking');
      expect(pedidos.single.value.keys.toSet(), {
        'token',
        'participante',
        'concurso',
        'apelido',
        'minutos',
        'acertos',
        'questoes',
      });
      expect(find.textContaining('Agora são 1'), findsOneWidget);

      await _tocar(tester, 'Sair e apagar meus dados');
      expect(pedidos.last.key, '/api/premium/ranking/sair');
      expect(pedidos.last.value.keys, ['participante']);
      expect(await ParticipacaoRanking.carregar(), isNull);
    });
  });

  group('materiais (#37)', () {
    final conteudo = utf8.encode('audio de teste');
    final material = MaterialPremium(
      tipo: 'audio',
      titulo: 'Resumo',
      url: 'https://api.tapiocageek.com.br/arquivos/a.mp3',
      sha256: sha256.convert(conteudo).toString(),
      tamanhoBytes: conteudo.length,
    );

    test('baixa uma vez e refaz o arquivo adulterado', () async {
      final pasta = await Directory.systemTemp.createTemp('materiais');
      addTearDown(() => pasta.delete(recursive: true));
      var downloads = 0;
      final servico = MateriaisPremiumService(
        pasta: () async => pasta,
        baixar: (_, _) async {
          downloads++;
          return conteudo;
        },
      );
      final arquivo = await servico.obter(material);
      expect(arquivo.path, endsWith('.mp3'));
      await servico.obter(material);
      expect(downloads, 1);
      await arquivo.writeAsString('adulterado');
      expect(await (await servico.obter(material)).readAsBytes(), conteudo);
      expect(downloads, 2);
    });

    test('rejeita conteúdo divergente e outra origem', () async {
      final pasta = await Directory.systemTemp.createTemp('materiais');
      addTearDown(() => pasta.delete(recursive: true));
      final servico = MateriaisPremiumService(
        pasta: () async => pasta,
        baixar: (_, _) async => utf8.encode('outra coisa....'),
      );
      await expectLater(servico.obter(material), throwsFormatException);
      await expectLater(
        servico.obter(
          MaterialPremium(
            tipo: 'audio',
            titulo: 'x',
            url: 'https://exemplo.com/a.mp3',
            sha256: material.sha256,
            tamanhoBytes: material.tamanhoBytes,
          ),
        ),
        throwsFormatException,
      );
    });

    testWidgets('lista os materiais só para Premium', (tester) async {
      final tela = MaterialApp(
        home: TelaMateriais(titulo: 'TRF', materiais: [material]),
      );
      await tester.pumpWidget(tela);
      expect(find.text('Resumo'), findsOneWidget);
      await PremiumGate.instance.setPremium(false);
      await tester.pumpAndSettle();
      expect(find.text('Resumo'), findsNothing);
    });
  });
}
