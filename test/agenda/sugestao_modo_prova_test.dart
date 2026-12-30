import 'package:cronos_edital/agenda/evento_concurso.dart';
import 'package:flutter_test/flutter_test.dart';

List<EventoConcurso> _eventos(List<Map<String, String>> itens) =>
    EventoConcurso.doJsonIa(itens, concursoId: 'c');

void main() {
  final hoje = DateTime(2026, 12, 29);

  group('EventoConcurso.sugerirModo', () {
    test('prova futura: pós-edital com a data da prova', () {
      final s = EventoConcurso.sugerirModo(
        _eventos([
          {'tipo': 'inscricao_inicio', 'data': '2026-12-01'},
          {'tipo': 'prova', 'data': '2027-03-14'},
        ]),
        hoje: hoje,
      );
      expect(s, isNotNull);
      expect(s!.preEdital, isFalse);
      expect(s.dataProva, DateTime(2027, 3, 14));
    });

    test('prova hoje conta como futura', () {
      final s = EventoConcurso.sugerirModo(
        _eventos([
          {'tipo': 'prova', 'data': '2026-12-29'},
        ]),
        hoje: hoje,
      );
      expect(s!.preEdital, isFalse);
      expect(s.dataProva, DateTime(2026, 12, 29));
    });

    test('prova já passada: pré-edital e sem data de prova', () {
      final s = EventoConcurso.sugerirModo(
        _eventos([
          {'tipo': 'prova', 'data': '2022-12-04'},
          {'tipo': 'resultado', 'data': '2023-02-02'},
        ]),
        hoje: hoje,
      );
      expect(s!.preEdital, isTrue);
      expect(s.dataProva, isNull);
    });

    test('sem prova, mas todos os eventos passados: pré-edital', () {
      final s = EventoConcurso.sugerirModo(
        _eventos([
          {'tipo': 'inscricao_fim', 'data': '2022-10-20'},
        ]),
        hoje: hoje,
      );
      expect(s!.preEdital, isTrue);
    });

    test('sem prova e com evento futuro: não decide nada', () {
      final s = EventoConcurso.sugerirModo(
        _eventos([
          {'tipo': 'inscricao_fim', 'data': '2022-10-20'},
          {'tipo': 'resultado', 'data': '2027-01-10'},
        ]),
        hoje: hoje,
      );
      expect(s, isNull);
    });

    test('sem eventos: não decide nada', () {
      expect(EventoConcurso.sugerirModo(const [], hoje: hoje), isNull);
    });

    test('várias provas: usa a primeira futura', () {
      final s = EventoConcurso.sugerirModo(
        _eventos([
          {'tipo': 'prova', 'data': '2022-12-04'},
          {'tipo': 'prova', 'data': '2027-05-02'},
        ]),
        hoje: hoje,
      );
      expect(s!.preEdital, isFalse);
      expect(s.dataProva, DateTime(2027, 5, 2));
    });
  });
}
