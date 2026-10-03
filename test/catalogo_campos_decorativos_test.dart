import 'package:flutter_test/flutter_test.dart';
import 'package:tracker_editais/servicos/catalogo_premium_security.dart';

/// Reproduz os 10 editais que o publicizador emite com o marcador premium
/// sem `CONCURSOS` ou com o `.txt` espúrio escolhido por ordem de `readdir`.
/// Neles `titulo` e `orgao` vêm vazios, `banca` traz a linha decorativa de
/// `=` e `cargo` traz o rótulo da ficha informativa.
const String _linhaDecorativa =
    '================================================================================';
const String _rotuloFicha = 'FICHA INFORMATIVA - EDITAL PREMIUM TRACK';

Map<String, dynamic> _editalQuebrado() => {
  'id': 'soldado-da-policia-militar-pmba',
  'titulo': '',
  'orgao': '',
  'banca': _linhaDecorativa,
  'cargo': _rotuloFicha,
  'ano': 2026,
  'descricao':
      'POLÍCIA MILITAR DO ESTADO DA BAHIA (PMBA) - EDITAL SAEB/05/2022',
  'arquivo': 'PMBA/edital.json',
  'arquivoNome': 'edital.json',
};

void main() {
  group('limpeza de campos residuais do catálogo legado', () {
    test('remove banca decorativa e rotulo de ficha, preservando o resto', () {
      final limpo = CatalogoPremiumSecurity.limparParaExibicao(
        _editalQuebrado(),
      );

      expect(limpo['banca'], '');
      expect(limpo['cargo'], '');
      expect(limpo['banca'], isNot(contains('=')));
      expect(limpo['cargo'], isNot(contains('FICHA INFORMATIVA')));
      // Campos legítimos não podem ser apagados.
      expect(limpo['descricao'], contains('SAEB/05/2022'));
      expect(limpo['arquivo'], 'PMBA/edital.json');
      expect(limpo['id'], 'soldado-da-policia-militar-pmba');
    });

    test('descobre orgao e titulo quando o publicizador os perdeu', () {
      final limpo = CatalogoPremiumSecurity.limparParaExibicao(
        _editalQuebrado(),
      );

      expect(limpo['orgao'], 'POLÍCIA MILITAR DO ESTADO DA BAHIA (PMBA)');
      expect(limpo['titulo'], isNotEmpty);
      expect(limpo['titulo'], isNot(contains('=')));
      expect(limpo['titulo'], isNot(contains('FICHA INFORMATIVA')));
    });

    test('corrige ano do edital a partir da descricao', () {
      final limpo = CatalogoPremiumSecurity.limparParaExibicao(
        _editalQuebrado(),
      );

      expect(limpo['ano'], '2022');
    });

    test('trata banca "A definir" como ausente, nunca como texto exibido', () {
      final limpo = CatalogoPremiumSecurity.limparParaExibicao({
        ..._editalQuebrado(),
        'banca': 'A definir',
      });

      expect(limpo['banca'], '');
    });

    test('não altera edital que já vem correto', () {
      const original = {
        'id': 'inspetor-policial',
        'titulo': 'Inspetor Policial',
        'orgao': 'Polícia Civil',
        'banca': 'Cebraspe',
        'cargo': 'Inspetor',
        'ano': '2026',
        'descricao': 'POLÍCIA CIVIL - EDITAL 01/2026',
      };

      final limpo = CatalogoPremiumSecurity.limparParaExibicao(original);

      expect(limpo['titulo'], 'Inspetor Policial');
      expect(limpo['orgao'], 'Polícia Civil');
      expect(limpo['banca'], 'Cebraspe');
      expect(limpo['cargo'], 'Inspetor');
    });

    test('não apaga título legítimo que contenha ponto e vírgula', () {
      final limpo = CatalogoPremiumSecurity.limparParaExibicao({
        'id': 'x',
        'titulo': 'Agente; Técnico',
        'banca': 'VUN',
      });

      expect(limpo['titulo'], 'Agente; Técnico');
      expect(limpo['banca'], 'VUN');
    });

    test('lança para entrada que não é um mapa de edital', () {
      expect(
        () => CatalogoPremiumSecurity.limparParaExibicao('não sou um edital'),
        throwsA(isA<FormatException>()),
      );
    });

    test('aplica a limpeza em toda a lista sem alterar o tamanho', () {
      final entrada = <Map<String, dynamic>>[
        _editalQuebrado(),
        {'id': 'ok', 'titulo': 'Ok', 'banca': 'Cespe'},
      ];

      final limpo = CatalogoPremiumSecurity.limparListaParaExibicao(entrada);

      expect(limpo, hasLength(2));
      expect(limpo.first['banca'], '');
      expect(limpo.last['banca'], 'Cespe');
    });
  });
}
