import 'package:flutter/foundation.dart';

import '../../agenda/agenda_service.dart';
import '../../db/app_storage.dart';
import '../../db/database_helper.dart';
import '../../log_utils.dart';
import 'lembrete.dart';
import 'planejador_lembretes.dart';
import 'reminder_scheduler.dart';

/// Orquestra os lembretes locais: lê dados e preferências, planeja e
/// entrega ao agendador da plataforma. Chamado ao abrir/retomar o app,
/// quando eventos mudam e quando as preferências mudam.
class LembretesService {
  LembretesService({ReminderScheduler? scheduler})
    : scheduler = scheduler ?? criarReminderScheduler();

  static LembretesService instancia = LembretesService();

  final ReminderScheduler scheduler;

  /// Fornecedor opcional do texto de metas do dia (#78).
  static String? Function(DateTime dia)? textoMetas;

  bool _escutando = false;
  Future<void>? _emAndamento;

  /// Lembretes do último planejamento (para a tela de preferências).
  final ValueNotifier<List<Lembrete>> ultimos = ValueNotifier(const []);

  void escutarAlteracoes() {
    if (_escutando) return;
    _escutando = true;
    AgendaService.alteracoes.addListener(() => reagendar());
  }

  Future<void> reagendar({DateTime? agora}) {
    // Serializa chamadas concorrentes.
    final anterior = _emAndamento ?? Future<void>.value();
    final atual = anterior.then((_) => _reagendar(agora ?? DateTime.now()));
    _emAndamento = atual.catchError((Object e, StackTrace st) {
      logErroTratado('LembretesService.reagendar', e, st);
    });
    return _emAndamento!;
  }

  Future<void> _reagendar(DateTime agora) async {
    final storage = await AppStorage.getInstance();
    final prefs = await PreferenciasLembretes.carregar(storage);
    if (!prefs.ativo || !scheduler.suportado) {
      await scheduler.cancelarTodos();
      ultimos.value = const [];
      return;
    }
    if (!await scheduler.temPermissao()) {
      ultimos.value = const [];
      return;
    }
    final fontes = await AgendaService.carregarFontes(storage);
    Set<String> dias = const {};
    try {
      dias = await DatabaseHelper.instance.getDiasEstudados();
    } catch (e) {
      logErroTratado('LembretesService.diasEstudados', e);
    }
    final lista = planejarLembretes(
      fontes: fontes,
      prefs: prefs,
      agora: agora,
      diasEstudados: dias,
      textoMetas: textoMetas,
      desde: kIsWeb ? DateTime(agora.year, agora.month, agora.day) : null,
    );
    await scheduler.substituirTodos(lista);
    ultimos.value = lista;
  }
}
