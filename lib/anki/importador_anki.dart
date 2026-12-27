import 'dart:convert';
import 'dart:typed_data';

import '../db/app_storage.dart';
import '../log_utils.dart';
import '../srs/srs_config.dart';
import 'apkg_import.dart';
import 'apkg_leitor.dart';
import 'midia_flashcards.dart';

/// Lê um .apkg/.colpkg e grava baralhos, cards, histórico e mídia no app.
class ImportadorAnki {
  ImportadorAnki({
    required this.storage,
    SrsConfig? config,
    Future<MidiaFlashcards> Function()? midia,
  }) : config = config ?? SrsConfig.atual.value,
       _midia = midia ?? MidiaFlashcards.instancia;

  final AppStorage storage;
  final SrsConfig config;
  final Future<MidiaFlashcards> Function() _midia;

  List<Map<String, dynamic>> _lista(String k) {
    final raw = storage.getString(k);
    if (raw == null || raw.isEmpty) return [];
    try {
      final d = jsonDecode(raw);
      return d is List
          ? d.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : [];
    } catch (e) {
      logErroTratado('ImportadorAnki._lista[$k]', e);
      return [];
    }
  }

  /// Baralhos que o app já tem (para dar nome aos cards em baralhos reaproveitados).
  List<Map<String, dynamic>> get decksExistentes =>
      _lista('ct_flashcard_decks');

  /// Só lê e converte (para a tela de confirmação).
  Future<ImportacaoAnki> preparar(
    Uint8List bytes, {
    required String concursoId,
    required String nomeArquivo,
  }) async {
    final col = await lerColecaoAnki(bytes);
    return prepararColecao(
      col,
      concursoId: concursoId,
      nomePadrao: nomeArquivo
          .replaceAll(RegExp(r'\.(apkg|colpkg|zip)$', caseSensitive: false), '')
          .trim(),
    );
  }

  /// Converte uma coleção já lida (ex.: direto do AnkiDroid).
  ImportacaoAnki prepararColecao(
    ColecaoAnki col, {
    required String concursoId,
    String nomePadrao = 'Anki',
  }) {
    return converterColecaoAnki(
      col,
      concursoId: concursoId,
      decksExistentes: _lista('ct_flashcard_decks'),
      cardsExistentes: _lista('ct_flashcards'),
      config: config,
      nomePadrao: nomePadrao.isEmpty ? 'Anki' : nomePadrao,
    );
  }

  /// Grava o que [preparar] devolveu. A mídia vai primeiro: se ela falhar,
  /// nada dos cards é gravado; se os cards falharem, volta o que havia.
  Future<void> gravar(ImportacaoAnki r) async {
    await (await _midia()).gravarVarias(r.midias);
    final decksAntes = storage.getString('ct_flashcard_decks');
    final cardsAntes = storage.getString('ct_flashcards');
    try {
      final decks = _lista('ct_flashcard_decks')..addAll(r.decksNovos);
      final cards = _lista('ct_flashcards')..addAll(r.cardsNovos);
      await storage.setString('ct_flashcard_decks', jsonEncode(decks));
      await storage.setString('ct_flashcards', jsonEncode(cards));
      if (r.log.isNotEmpty) {
        final log = _lista('ct_flashcard_log')..addAll(r.log);
        await storage.setString('ct_flashcard_log', jsonEncode(log));
      }
    } catch (e) {
      try {
        if (decksAntes != null) {
          await storage.setString('ct_flashcard_decks', decksAntes);
        }
        if (cardsAntes != null) {
          await storage.setString('ct_flashcards', cardsAntes);
        }
      } catch (e2) {
        logErroTratado('ImportadorAnki.gravar.rollback', e2);
      }
      rethrow;
    }
  }
}

/// Texto do resumo mostrado antes de importar.
String resumoImportacaoAnki(ImportacaoAnki r, String nomeArquivo) {
  final linhas = <String>[
    '${r.cardsNovos.length} card(s) em "$nomeArquivo".',
    if (r.decksNovos.isNotEmpty)
      '${r.decksNovos.length} baralho(s) novo(s) (subbaralhos mantidos).',
    if (r.comMidia > 0 && r.midiaAusente == 0)
      '${r.comMidia} card(s) com imagem ou áudio (${r.midias.length} arquivo(s)).',
    if (r.agendadosSemHistorico > 0)
      '${r.agendadosSemHistorico} card(s) chegam com o agendamento atual do AnkiDroid.'
    else if (r.revisoes > 0)
      'Histórico de ${r.revisoes} revisão(ões): os cards já chegam agendados.'
    else
      'Sem histórico de revisões: os cards entram como novos.',
    if (r.midiaAusente > 0)
      '${r.midiaAusente} card(s) têm imagem ou áudio que o AnkiDroid não '
          'compartilha com outros apps: para trazer a mídia, exporte o baralho '
          'como .apkg e use "Importar do Anki".',
    if (r.suspensos > 0)
      '${r.suspensos} card(s) suspenso(s) no Anki continuam suspensos.',
    if (r.duplicados > 0)
      '${r.duplicados} card(s) já importado(s) antes serão pulados.',
    if (r.tiposIgnorados.isNotEmpty)
      'Não suportado (ignorado): ${r.tiposIgnorados.join(', ')}.',
    if (r.midiaIgnorada > 0)
      '${r.midiaIgnorada} arquivo(s) de mídia grandes demais foram ignorados.',
  ];
  return linhas.join('\n');
}
