import 'dart:convert';

import 'agenda_service.dart';
import 'evento_concurso.dart';

/// Exportação iCalendar (RFC 5545) da agenda — issue #63.
///
/// Gera texto puro; quem chama decide se compartilha (Android) ou baixa
/// (web). Eventos de prazo são de dia inteiro (`VALUE=DATE`); eventos com
/// hora usam horário local flutuante com `TZID=America/Sao_Paulo` e um
/// `VTIMEZONE` mínimo (o Brasil não tem horário de verão desde 2019).
/// UIDs são estáveis por registro, então reimportar atualiza em vez de
/// duplicar.
class IcsExporter {
  const IcsExporter({this.dominioUid = 'cronos-edital.local'});

  final String dominioUid;

  static const tzid = 'America/Sao_Paulo';

  String exportar({
    required List<Map<String, dynamic>> concursos,
    required List<EventoConcurso> eventos,
    List<AgendaItem> blocosEstudo = const [],
    DateTime? agora,
  }) {
    final stamp = _utc(agora ?? DateTime.now());
    final nomes = {
      for (final c in concursos) c['id']?.toString() ?? '': nomeConcurso(c),
    };
    final linhas = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Cronos Edital//Agenda//PT-BR',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'X-WR-CALNAME:Cronos Edital',
      'X-WR-TIMEZONE:$tzid',
      'BEGIN:VTIMEZONE',
      'TZID:$tzid',
      'BEGIN:STANDARD',
      'DTSTART:19700101T000000',
      'TZOFFSETFROM:-0300',
      'TZOFFSETTO:-0300',
      'TZNAME:-03',
      'END:STANDARD',
      'END:VTIMEZONE',
    ];

    final provasExportadas = <String>{};
    for (final c in concursos) {
      final prova = dataProvaDe(c);
      if (prova == null) continue;
      final id = c['id']?.toString() ?? '';
      provasExportadas.add(id);
      linhas.addAll(
        _evento(
          uid: 'prova-$id@$dominioUid',
          stamp: stamp,
          dia: prova,
          resumo: 'Prova: ${nomeConcurso(c)}',
          descricao: [
            if ((c['banca'] ?? '').toString().isNotEmpty)
              'Banca: ${c['banca']}',
            if ((c['cargo'] ?? '').toString().isNotEmpty)
              'Cargo: ${c['cargo']}',
          ].join('\n'),
          alarmesDias: const [7, 1],
        ),
      );
    }

    for (final e in eventos) {
      if (e.tipo == TipoEvento.prova &&
          provasExportadas.contains(e.concursoId) &&
          e.hora == null) {
        continue;
      }
      final concurso = nomes[e.concursoId];
      linhas.addAll(
        _evento(
          uid: 'evento-${e.id}@$dominioUid',
          stamp: stamp,
          dia: e.data,
          hora: e.hora,
          resumo: concurso == null ? e.titulo : '${e.titulo} — $concurso',
          descricao: [e.tipo.rotulo, if (e.nota != null) e.nota!].join('\n'),
          alarmesDias: e.tipo == TipoEvento.prova ? const [7, 1] : const [1],
          concluido: e.concluido,
        ),
      );
    }

    for (final b in blocosEstudo) {
      if (b.tipo != TipoItemAgenda.estudo) continue;
      linhas.addAll(
        _evento(
          uid: '${b.id}@$dominioUid',
          stamp: stamp,
          dia: b.dia,
          resumo:
              '${b.titulo}${b.subtitulo == null ? '' : ' — ${b.subtitulo}'}',
          descricao: 'Bloco do cronograma de estudos',
          transparente: true,
        ),
      );
    }

    linhas.add('END:VCALENDAR');
    return '${linhas.map(_dobrar).join('\r\n')}\r\n';
  }

  List<String> _evento({
    required String uid,
    required String stamp,
    required DateTime dia,
    String? hora,
    required String resumo,
    String descricao = '',
    List<int> alarmesDias = const [],
    bool concluido = false,
    bool transparente = false,
  }) {
    final l = <String>[
      'BEGIN:VEVENT',
      'UID:${_escapar(uid)}',
      'DTSTAMP:$stamp',
    ];
    if (hora != null && RegExp(r'^\d{2}:\d{2}$').hasMatch(hora)) {
      final h = hora.replaceAll(':', '');
      l.add('DTSTART;TZID=$tzid:${_data(dia)}T${h}00');
      final fim = DateTime(
        dia.year,
        dia.month,
        dia.day,
        int.parse(hora.substring(0, 2)),
        int.parse(hora.substring(3)),
      ).add(const Duration(hours: 1));
      l.add(
        'DTEND;TZID=$tzid:${_data(fim)}T'
        '${fim.hour.toString().padLeft(2, '0')}'
        '${fim.minute.toString().padLeft(2, '0')}00',
      );
    } else {
      l.add('DTSTART;VALUE=DATE:${_data(dia)}');
      l.add(
        'DTEND;VALUE=DATE:'
        '${_data(DateTime(dia.year, dia.month, dia.day + 1))}',
      );
    }
    l.add('SUMMARY:${_escapar(resumo)}');
    if (descricao.isNotEmpty) l.add('DESCRIPTION:${_escapar(descricao)}');
    if (transparente) l.add('TRANSP:TRANSPARENT');
    if (concluido) l.add('STATUS:CANCELLED');
    for (final d in alarmesDias) {
      l.addAll([
        'BEGIN:VALARM',
        'ACTION:DISPLAY',
        'DESCRIPTION:${_escapar(resumo)}',
        'TRIGGER:-P${d}D',
        'END:VALARM',
      ]);
    }
    l.add('END:VEVENT');
    return l;
  }

  static String _data(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}'
      '${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';

  static String _utc(DateTime d) {
    final u = d.toUtc();
    return '${_data(u)}T'
        '${u.hour.toString().padLeft(2, '0')}'
        '${u.minute.toString().padLeft(2, '0')}'
        '${u.second.toString().padLeft(2, '0')}Z';
  }

  /// Escape de TEXT (RFC 5545 §3.3.11).
  static String _escapar(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll(';', '\\;')
      .replaceAll(',', '\\,')
      .replaceAll('\r\n', '\\n')
      .replaceAll('\n', '\\n')
      .replaceAll('\r', '');

  /// Dobra linhas em 75 octetos UTF-8 sem partir caracteres (§3.1).
  static String _dobrar(String linha) {
    final bytes = utf8.encode(linha);
    if (bytes.length <= 75) return linha;
    final partes = <String>[];
    var atual = StringBuffer();
    var tamanho = 0;
    var limite = 75;
    for (final rune in linha.runes) {
      final ch = String.fromCharCode(rune);
      final n = utf8.encode(ch).length;
      if (tamanho + n > limite) {
        partes.add(atual.toString());
        atual = StringBuffer();
        tamanho = 0;
        limite = 74; // espaço inicial da continuação conta 1 octeto
      }
      atual.write(ch);
      tamanho += n;
    }
    partes.add(atual.toString());
    return partes.join('\r\n ');
  }
}
