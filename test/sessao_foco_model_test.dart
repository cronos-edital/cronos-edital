import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/domain/models/sessao_foco.dart';

void main() {
  final inicio = DateTime.utc(2026, 10, 13, 12);

  SessaoFoco criar({
    EstadoSessaoFoco estado = EstadoSessaoFoco.executando,
    int acumulado = 120,
    DateTime? retomadoEm,
  }) {
    return SessaoFoco(
      id: 'foco-1',
      concursoId: 'c1',
      concursoNome: 'Receita Federal',
      materiaId: 'm1',
      materiaNome: 'Português',
      topicoId: 't1',
      estado: estado,
      iniciadoEm: inicio,
      duracaoAcumuladaSegundos: acumulado,
      retomadoEm: retomadoEm ?? inicio.add(const Duration(minutes: 2)),
      updatedAt: inicio.add(const Duration(minutes: 2)),
      origemUltimaTransicao: 'flutter',
      modoFocoAtivo: true,
      historicoRegistrado: false,
    );
  }

  test('serializa e restaura todos os campos da sessão foco', () {
    final sessao = criar();

    final restaurada = SessaoFoco.fromJson(sessao.toJson());

    expect(restaurada.toJson(), sessao.toJson());
    expect(restaurada.schemaVersion, 1);
  });

  test('serializa timestamps em UTC para interoperar com Android', () {
    final local = DateTime(2026, 10, 13, 12);
    final value = SessaoFoco(
      id: 'foco-local',
      concursoId: 'c1',
      concursoNome: 'Receita',
      materiaId: 'm1',
      materiaNome: 'Português',
      estado: EstadoSessaoFoco.executando,
      iniciadoEm: local,
      duracaoAcumuladaSegundos: 0,
      retomadoEm: local,
      updatedAt: local,
      origemUltimaTransicao: 'teste',
      modoFocoAtivo: true,
      historicoRegistrado: false,
    ).toJson();

    expect(value['iniciadoEm'], endsWith('Z'));
    expect(value['retomadoEm'], endsWith('Z'));
    expect(value['updatedAt'], endsWith('Z'));
  });

  test('rejeita identificadores obrigatórios vazios', () {
    for (final campo in ['id', 'concursoId', 'materiaId']) {
      final json = criar().toJson()..[campo] = '  ';

      expect(
        () => SessaoFoco.fromJson(json),
        throwsA(isA<FormatException>()),
        reason: campo,
      );
    }
  });

  test('rejeita versão de schema desconhecida', () {
    final json = criar().toJson()..['schemaVersion'] = 2;

    expect(() => SessaoFoco.fromJson(json), throwsA(isA<FormatException>()));
  });

  test('calcula duração por timestamp somente enquanto executando', () {
    final executando = criar();
    final agora = inicio.add(const Duration(minutes: 5));

    expect(executando.duracaoEm(agora), 300);

    final pausada = executando.pausar(agora, 'flutter');
    expect(pausada.estado, EstadoSessaoFoco.pausada);
    expect(pausada.duracaoEm(inicio.add(const Duration(hours: 1))), 300);

    final encerrada = pausada.encerrar(
      inicio.add(const Duration(hours: 2)),
      'android',
    );
    expect(encerrada.estado, EstadoSessaoFoco.encerradaPendente);
    expect(encerrada.duracaoEm(inicio.add(const Duration(hours: 3))), 300);
  });

  test('pausa e retoma sem perder duração acumulada', () {
    final sessao = criar();
    final pausaEm = inicio.add(const Duration(minutes: 5));
    final retomadaEm = inicio.add(const Duration(minutes: 10));

    final pausada = sessao.pausar(pausaEm, 'notificacao');
    final retomada = pausada.retomar(retomadaEm, 'flutter');

    expect(retomada.estado, EstadoSessaoFoco.executando);
    expect(retomada.duracaoAcumuladaSegundos, 300);
    expect(retomada.retomadoEm, retomadaEm);
    expect(retomada.duracaoEm(inicio.add(const Duration(minutes: 12))), 420);
  });

  test('transições repetidas são idempotentes', () {
    final sessao = criar();
    final agora = inicio.add(const Duration(minutes: 5));
    final pausada = sessao.pausar(agora, 'flutter');
    final encerrada = pausada.encerrar(agora, 'flutter');

    expect(sessao.retomar(agora, 'flutter'), same(sessao));
    expect(pausada.pausar(agora, 'flutter'), same(pausada));
    expect(encerrada.encerrar(agora, 'flutter'), same(encerrada));
    expect(encerrada.pausar(agora, 'flutter'), same(encerrada));
    expect(encerrada.retomar(agora, 'flutter'), same(encerrada));
  });

  test('relógio regressivo nunca reduz duração acumulada', () {
    final sessao = criar(acumulado: 120);
    final antesDaRetomada = inicio.add(const Duration(minutes: 1));

    expect(sessao.duracaoEm(antesDaRetomada), 120);
    expect(
      sessao.pausar(antesDaRetomada, 'flutter').duracaoAcumuladaSegundos,
      120,
    );
  });
}
