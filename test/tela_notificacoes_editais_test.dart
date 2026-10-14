import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/servicos/notificacoes_editais_service.dart';
import 'package:tracker_editais/servicos/premium_gate.dart';

import 'package:tracker_editais/telas/tela_editais_premium.dart';
import 'package:tracker_editais/telas/tela_notificacoes_editais.dart';

NotificacaoEdital _entrega({
  required int id,
  required String editalId,
  required String titulo,
  String? lidoEm,
}) => NotificacaoEdital.fromJson(<String, Object?>{
  'id': id,
  'edital_id': editalId,
  'titulo': titulo,
  'orgao': 'Órgão de teste',
  'criado_em': '2026-03-04T12:00:00.000Z',
  'lido_em': lidoEm,
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // Estas telas só verificam a navegação/glue com TelaEditaisPremium, não
    // o carregamento do catálogo em si -- marcar Premium evita que o teste
    // dispare chamadas de rede reais da cota Free (sem HttpClient mockado).
    PremiumGate.instance.premiumNotifier.value = true;
  });

  testWidgets('mostra estado vazio quando não há entregas', (
    WidgetTester tester,
  ) async {
    final servico = _ServicoFake(
      caixa: const CaixaNotificacoes(
        items: <NotificacaoEdital>[],
        unreadCount: 0,
      ),
    );

    await tester.pumpWidget(
      _hospedar(TelaNotificacoesEditais(servico: servico)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nenhuma entrega de editais.'), findsOneWidget);
  });

  testWidgets('separa histórico lido de não lido e mostra o contador', (
    WidgetTester tester,
  ) async {
    final servico = _ServicoFake(
      caixa: CaixaNotificacoes(
        items: <NotificacaoEdital>[
          _entrega(id: 9, editalId: 'tce-2026', titulo: 'Edital do TCE'),
          _entrega(
            id: 5,
            editalId: 'guarda-2026',
            titulo: 'Edital da Guarda',
            lidoEm: '2026-02-02T10:00:00.000Z',
          ),
        ],
        unreadCount: 1,
      ),
    );

    await tester.pumpWidget(
      _hospedar(TelaNotificacoesEditais(servico: servico)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edital do TCE'), findsOneWidget);
    expect(find.text('Edital da Guarda'), findsOneWidget);
    expect(find.text('1 não lida'), findsOneWidget);
    expect(find.textContaining('Lido'), findsOneWidget);
    expect(find.textContaining('Não lida'), findsOneWidget);
  });

  testWidgets('falha de sincronização preserva os itens e avisa', (
    WidgetTester tester,
  ) async {
    final servico = _ServicoFake(
      caixa: CaixaNotificacoes(
        items: <NotificacaoEdital>[
          _entrega(id: 9, editalId: 'tce-2026', titulo: 'Edital do TCE'),
        ],
        unreadCount: 1,
        erroDeSincronizacao: true,
      ),
    );

    await tester.pumpWidget(
      _hospedar(TelaNotificacoesEditais(servico: servico)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edital do TCE'), findsOneWidget);
    expect(
      find.text('Mostrando o histórico salvo. Não foi possível atualizar.'),
      findsOneWidget,
    );
  });

  testWidgets('toque marca como lida antes de navegar para o edital', (
    WidgetTester tester,
  ) async {
    final item = _entrega(id: 9, editalId: 'tce-2026', titulo: 'Edital do TCE');
    final servico = _ServicoFake(
      caixa: CaixaNotificacoes(
        items: <NotificacaoEdital>[item],
        unreadCount: 1,
      ),
    );

    await tester.pumpWidget(
      _hospedar(TelaNotificacoesEditais(servico: servico)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edital do TCE'));
    await tester.pump();
    // Depois da navegação, TelaEditaisPremium sempre tenta buscar o
    // catálogo/cota na rede (issue da cota Free); sem HttpClient mockado
    // isso nunca resolve neste ambiente de teste -- pumpAndSettle ficaria
    // esperando pra sempre. Pumps limitados bastam pra validar a navegação.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    expect(servico.marcados.single.id, 9);
    expect(find.byType(TelaEditaisPremium), findsOneWidget);
    final tela = tester.widget<TelaEditaisPremium>(
      find.byType(TelaEditaisPremium),
    );
    expect(tela.buscaInicial, 'tce-2026');
  });

  testWidgets('edital indisponível mantém a entrega no histórico', (
    WidgetTester tester,
  ) async {
    final servico = _ServicoFake(
      caixa: CaixaNotificacoes(
        items: <NotificacaoEdital>[
          _entrega(id: 9, editalId: 'sumido-2026', titulo: 'Edital removido'),
        ],
        unreadCount: 1,
      ),
    );

    await tester.pumpWidget(
      _hospedar(TelaNotificacoesEditais(servico: servico)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edital removido'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // O catálogo não tem o edital, mas a entrega não some: o usuário é levado
    // à biblioteca e volta com o histórico intacto.
    expect(find.byType(TelaEditaisPremium), findsOneWidget);

    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Edital removido'), findsOneWidget);
  });

  testWidgets('falha ao marcar mantém a entrega como não lida', (
    WidgetTester tester,
  ) async {
    final servico = _ServicoFake(
      caixa: CaixaNotificacoes(
        items: <NotificacaoEdital>[
          _entrega(id: 9, editalId: 'tce-2026', titulo: 'Edital do TCE'),
        ],
        unreadCount: 1,
      ),
      falhaAoMarcar: true,
    );

    await tester.pumpWidget(
      _hospedar(TelaNotificacoesEditais(servico: servico)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Edital do TCE'));
    await tester.pumpAndSettle();

    expect(find.byType(TelaEditaisPremium), findsNothing);
    expect(find.text('Edital do TCE'), findsOneWidget);
    expect(
      find.text('Não foi possível marcar a entrega como lida.'),
      findsOneWidget,
    );
  });
}

Widget _hospedar(Widget tela) => MaterialApp(home: tela);

/// Serviço isolado: a tela só depende do contrato de `carregar()`,
/// `marcarComoLida()` e do notifier de não lidas.
class _ServicoFake implements NotificacoesEditaisService {
  _ServicoFake({required this.caixa, this.falhaAoMarcar = false});

  final CaixaNotificacoes? caixa;
  final bool falhaAoMarcar;
  final List<NotificacaoEdital> marcados = <NotificacaoEdital>[];

  @override
  final ValueNotifier<int> naoLidas = ValueNotifier<int>(0);

  @override
  Future<CaixaNotificacoes?> carregar() async => caixa;

  @override
  Future<NotificacaoEdital> marcarComoLida(NotificacaoEdital item) async {
    if (falhaAoMarcar) {
      throw StateError('Não foi possível marcar a notificação como lida.');
    }
    marcados.add(item);
    return NotificacaoEdital(
      id: item.id,
      editalId: item.editalId,
      titulo: item.titulo,
      orgao: item.orgao,
      criadoEm: item.criadoEm,
      lidoEm: DateTime.utc(2026, 3, 5),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
