import 'package:test/test.dart';
import 'package:ferramenta_gerar_licenca/catalogo_premium.dart';

void main() {
  test('recupera título, órgão e ano a partir da descrição e da pasta', () {
    final resumo = catalogoPremiumResumo({
      'id': 'soldado-da-policia-militar-pmba',
      'titulo': '',
      'orgao': '',
      'banca':
          '================================================================================',
      'cargo': 'FICHA INFORMATIVA - EDITAL PREMIUM TRACK',
      'ano': 2026,
      'descricao':
          'POLÍCIA MILITAR DO ESTADO DA BAHIA (PMBA) - EDITAL SAEB/05/2022',
      'arquivo': 'Soldado%20da%20Pol%C3%ADcia%20Militar%20(PMBA)/Edital.json',
    });

    expect(resumo['titulo'], 'Soldado da Polícia Militar (PMBA)');
    expect(resumo['orgao'], 'POLÍCIA MILITAR DO ESTADO DA BAHIA (PMBA)');
    expect(resumo['ano'], '2022');
    expect(resumo['banca'], '');
    expect(resumo['cargo'], '');
  });

  test('usa o título publicado quando ele existe', () {
    final resumo = catalogoPremiumResumo({
      'id': 'agente-censitario',
      'titulo': 'Agente Censitário Municipal',
      'orgao': 'IBGE',
      'banca': 'IBGE',
      'cargo': 'Agente Censitário Municipal',
      'ano': 2026,
      'descricao':
          'INSTITUTO BRASILEIRO DE GEOGRAFIA E ESTATÍSTICA - EDITAL 01/2026',
      'arquivo': 'Agente%20Censitário/Edital.json',
    });
    expect(resumo['titulo'], 'Agente Censitário Municipal');
    expect(resumo['ano'], '2026');
  });

  test('não inventa banca a partir do órgão', () {
    final resumo = catalogoPremiumResumo({
      'id': 'oficial-de-justica-tjmg',
      'titulo': '',
      'orgao': '',
      'banca': '',
      'cargo': '',
      'ano': 2026,
      'descricao':
          'TRIBUNAL DE JUSTIÇA DO ESTADO DE MINAS GERAIS (TJMG) - EDITAL 01/2022',
      'arquivo': 'Oficial%20de%20Justiça%20(TJMG)/Edital.json',
    });
    expect(resumo['titulo'], 'Oficial de Justiça (TJMG)');
    expect(
      resumo['orgao'],
      'TRIBUNAL DE JUSTIÇA DO ESTADO DE MINAS GERAIS (TJMG)',
    );
    expect(resumo['banca'], '');
  });

  test('descrição genérica não vira órgão nem título', () {
    final resumo = catalogoPremiumResumo({
      'id': 'x',
      'titulo': '',
      'orgao': '',
      'banca': '',
      'cargo': '',
      'ano': 2026,
      'descricao': 'Descrição genérica do edital.',
      'arquivo': 'Edital%20Unico/Edital.json',
    });
    expect(resumo['titulo'], 'Edital Unico');
    expect(resumo['orgao'], '');
  });

  test('expõe a imagem do edital resolvida contra a raiz do painel', () {
    final resumo = catalogoPremiumResumo({
      'id': 'soldado',
      'titulo': 'Soldado da PMBA',
      'imagem':
          'Soldado%20da%20Pol%C3%ADcia%20Militar%20(PMBA)/card_premium.png',
      'arquivo': 'Soldado%20da%20Pol%C3%ADcia%20Militar%20(PMBA)/Edital.json',
    });
    expect(
      resumo['imagem'],
      '/Soldado%20da%20Pol%C3%ADcia%20Militar%20(PMBA)/card_premium.png',
    );
  });

  test('imagem ausente vira string vazia, não null', () {
    final resumo = catalogoPremiumResumo({'id': 'x', 'titulo': 'X'});
    expect(resumo['imagem'], '');
  });
}
