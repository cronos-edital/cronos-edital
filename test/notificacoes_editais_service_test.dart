import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker_editais/servicos/notificacoes_editais_service.dart';
import 'package:tracker_editais/servicos/offline_license.dart';

const String _chaveCache = 'notificacoes_editais_cache_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test(
    'consulta a caixa com Authorization e X-Device-Code do aparelho',
    () async {
      final cliente = _ClienteFake(
        respostas: <_Resposta>[
          _Resposta(
            200,
            jsonEncode(<String, Object?>{
              'items': <Object?>[
                <String, Object?>{
                  'id': 7,
                  'edital_id': 'policia-2026',
                  'titulo': 'Edital da Polícia',
                  'orgao': 'Polícia',
                  'criado_em': '2026-03-04T12:00:00.000Z',
                  'lido_em': null,
                },
              ],
              'unreadCount': 1,
            }),
          ),
        ],
      );
      final servico = NotificacoesEditaisService(
        client: cliente,
        licenseService: _LicencaFake(token: 'token-ativo', codigo: 'ABC123'),
      );

      final caixa = await servico.carregar();

      expect(caixa, isNotNull);
      expect(caixa!.unreadCount, 1);
      expect(caixa.items.single.editalId, 'policia-2026');
      expect(caixa.items.single.lida, isFalse);
      expect(caixa.erroDeSincronizacao, isFalse);
      expect(cliente.pedidos.single.method, 'GET');
      expect(
        cliente.pedidos.single.url.toString(),
        'https://cronoseditais.vercel.app/api/dispositivo/notificacoes-editais',
      );
      expect(
        cliente.pedidos.single.headers['Authorization'],
        'Bearer token-ativo',
      );
      expect(cliente.pedidos.single.headers['X-Device-Code'], 'ABC123');
      expect(await _cacheBruto(), contains('policia-2026'));
    },
  );

  test('401 mantém o histórico e sinaliza erro de sincronização', () async {
    _semearCache();
    final cliente = _ClienteFake(respostas: <_Resposta>[_Resposta(401, '{}')]);
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(token: 'token-ativo', codigo: 'ABC123'),
    );

    final caixa = await servico.carregar();

    expect(caixa?.items, hasLength(2));
    expect(caixa?.erroDeSincronizacao, isTrue);
    expect(await _cacheBruto(), contains('guarda-2026'));
  });

  test('403 mantém o histórico e sinaliza erro de sincronização', () async {
    _semearCache();
    final cliente = _ClienteFake(respostas: <_Resposta>[_Resposta(403, '{}')]);
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(token: 'token-ativo', codigo: 'ABC123'),
    );

    final caixa = await servico.carregar();

    expect(caixa?.items, hasLength(2));
    expect(caixa?.erroDeSincronizacao, isTrue);
  });

  test('falha de rede preserva o cache local', () async {
    _semearCache();
    final cliente = _ClienteFake(
      respostas: <_Resposta>[],
      erro: const SocketException('sem conexão'),
    );
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(token: 'token-ativo', codigo: 'ABC123'),
    );

    final caixa = await servico.carregar();

    expect(caixa?.unreadCount, 1);
    expect(caixa?.items.map((item) => item.editalId), contains('tce-2026'));
    expect(caixa?.erroDeSincronizacao, isTrue);
  });

  test('sem licença ativa não chama a API e devolve o cache', () async {
    _semearCache();
    final cliente = _ClienteFake(respostas: <_Resposta>[]);
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(),
    );

    final caixa = await servico.carregar();

    expect(caixa?.items, hasLength(2));
    expect(cliente.pedidos, isEmpty);
  });

  test('primeira carga sem licença não inventa caixa vazia', () async {
    final cliente = _ClienteFake(respostas: <_Resposta>[]);
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(),
    );

    expect(await servico.carregar(), isNull);
  });

  test('marcar como lida envia PATCH e atualiza o contador em cache', () async {
    _semearCache();
    final cliente = _ClienteFake(
      corpoDaCaixa: jsonEncode(<String, Object>{
        'items': <Object?>[
          <String, Object?>{
            'id': 9,
            'edital_id': 'tce-2026',
            'titulo': 'Edital do TCE',
            'orgao': 'TCE',
            'criado_em': '2026-03-04T12:00:00.000Z',
            'lido_em': null,
          },
        ],
        'unreadCount': 1,
      }),
      respostas: <_Resposta>[
        _Resposta(
          200,
          jsonEncode(<String, Object?>{
            'id': 9,
            'edital_id': 'tce-2026',
            'titulo': 'Edital do TCE',
            'orgao': 'TCE',
            'criado_em': '2026-03-04T12:00:00.000Z',
            'lido_em': '2026-03-05T09:00:00.000Z',
          }),
        ),
      ],
    );
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(token: 'token-ativo', codigo: 'ABC123'),
    );

    await servico.carregar();
    final atualizada = await servico.marcarComoLida(
      NotificacaoEdital.fromJson(<String, Object?>{
        'id': 9,
        'edital_id': 'tce-2026',
        'titulo': 'Edital do TCE',
        'orgao': 'TCE',
        'criado_em': '2026-03-04T12:00:00.000Z',
        'lido_em': null,
      }),
    );

    expect(atualizada.lida, isTrue);
    expect(cliente.pedidos.last.method, 'PATCH');
    expect(
      cliente.pedidos.last.url.toString(),
      'https://cronoseditais.vercel.app/api/dispositivo/notificacoes-editais/9/lida',
    );
    expect(cliente.pedidos.last.headers['Authorization'], 'Bearer token-ativo');
    expect(cliente.pedidos.last.headers['X-Device-Code'], 'ABC123');
    expect(await _cacheBruto(), contains('"unreadCount":0'));
  });

  test('PATCH rejeitado não marca a notificação como lida', () async {
    _semearCache();
    final cliente = _ClienteFake(respostas: <_Resposta>[_Resposta(403, '{}')]);
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(token: 'token-ativo', codigo: 'ABC123'),
    );

    await servico.carregar();
    await expectLater(
      servico.marcarComoLida(
        NotificacaoEdital.fromJson(<String, Object?>{
          'id': 9,
          'edital_id': 'tce-2026',
          'titulo': 'Edital do TCE',
          'orgao': 'TCE',
          'criado_em': '2026-03-04T12:00:00.000Z',
          'lido_em': null,
        }),
      ),
      throwsStateError,
    );
    expect(await _cacheBruto(), contains('"unreadCount":1'));
  });

  test('sem licença ativa marcar como lida falha antes da rede', () async {
    final cliente = _ClienteFake(respostas: <_Resposta>[]);
    final servico = NotificacoesEditaisService(
      client: cliente,
      licenseService: _LicencaFake(),
    );

    await expectLater(
      servico.marcarComoLida(
        NotificacaoEdital.fromJson(<String, Object?>{
          'id': 4,
          'edital_id': 'inspetor-2026',
          'titulo': 'Edital do inspetor',
          'orgao': 'Inspetoria',
          'criado_em': '2026-03-04T12:00:00.000Z',
          'lido_em': null,
        }),
      ),
      throwsStateError,
    );
    expect(cliente.pedidos, isEmpty);
  });
}

/// Cache persistido de referência: uma entrega não lida e uma já lida.
void _semearCache() {
  SharedPreferences.setMockInitialValues(<String, Object>{
    _chaveCache: jsonEncode(<String, Object>{
      'items': <Object?>[
        <String, Object?>{
          'id': 9,
          'edital_id': 'tce-2026',
          'titulo': 'Edital do TCE',
          'orgao': 'TCE',
          'criado_em': '2026-03-04T12:00:00.000Z',
          'lido_em': null,
        },
        <String, Object?>{
          'id': 5,
          'edital_id': 'guarda-2026',
          'titulo': 'Edital da Guarda',
          'orgao': 'Guarda',
          'criado_em': '2026-02-01T10:00:00.000Z',
          'lido_em': '2026-02-02T10:00:00.000Z',
        },
      ],
      'unreadCount': 1,
    }),
  });
}

Future<String?> _cacheBruto() async =>
    (await SharedPreferences.getInstance()).getString(_chaveCache);

class _Resposta {
  _Resposta(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

class _ClienteFake extends http.BaseClient {
  _ClienteFake({required this.respostas, this.erro, this.corpoDaCaixa});

  final List<_Resposta> respostas;
  final Object? erro;

  /// Corpo devolvido no GET da caixa. Sem ele, o GET consome `respostas`.
  final String? corpoDaCaixa;
  final List<http.BaseRequest> pedidos = <http.BaseRequest>[];
  int _indice = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    pedidos.add(request);
    final falha = erro;
    if (falha != null) throw falha;
    final corpoDaCaixa = this.corpoDaCaixa;
    final resposta = request.method == 'GET' && corpoDaCaixa != null
        ? _Resposta(200, corpoDaCaixa)
        : respostas[_indice++];
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(resposta.body)),
      resposta.statusCode,
    );
  }
}

/// Licença isolada: o teste do cliente HTTP não depende de assinatura Ed25519
/// real, só do contrato com `activeToken()`/`deviceCode()`.
class _LicencaFake implements OfflineLicenseService {
  _LicencaFake({this.token, this.codigo = 'ABC123'});

  final String? token;
  final String codigo;

  @override
  Future<String?> activeToken() async => token;

  @override
  Future<String> deviceCode() async => codigo;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
