import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tracker_editais/db/app_storage.dart';
import 'package:tracker_editais/domain/models/sessao_foco.dart';
import 'package:tracker_editais/servicos/sessao_foco_repository.dart';

void main() {
  late AppStorageSessaoFocoRepository repository;
  late AppStorage storage;

  final inicio = DateTime.utc(2026, 10, 13, 12);
  final sessao = SessaoFoco(
    id: 'foco-repo',
    concursoId: 'c1',
    concursoNome: 'Receita',
    materiaId: 'm1',
    materiaNome: 'Português',
    estado: EstadoSessaoFoco.executando,
    iniciadoEm: inicio,
    duracaoAcumuladaSegundos: 0,
    retomadoEm: inicio,
    updatedAt: inicio,
    origemUltimaTransicao: 'teste',
    modoFocoAtivo: true,
    historicoRegistrado: false,
  );

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    storage = await AppStorage.getInstance();
    repository = AppStorageSessaoFocoRepository(storage);
  });

  setUp(() async {
    await repository.remover();
  });

  test('retorna null quando não existe sessão ativa', () async {
    expect(await repository.ler(), isNull);
  });

  test('persiste e restaura snapshot completo', () async {
    await repository.salvar(sessao);

    final restaurada = await repository.ler();

    expect(restaurada?.toJson(), sessao.toJson());
  });

  test('remove sessão persistida', () async {
    await repository.salvar(sessao);

    await repository.remover();

    expect(await repository.ler(), isNull);
  });

  test('remove JSON inválido sem criar sessão', () async {
    await storage.setString(
      AppStorageSessaoFocoRepository.storageKey,
      '{json-invalido',
    );

    expect(await repository.ler(), isNull);
    expect(
      storage.getString(AppStorageSessaoFocoRepository.storageKey),
      isNull,
    );
  });
}
