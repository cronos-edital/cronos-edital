import 'package:ferramenta_gerar_licenca/banco_licencas.dart';
import 'package:ferramenta_gerar_licenca/configuracoes_site.dart';
import 'package:test/test.dart';

void main() {
  group('ConfiguracoesSite', () {
    test('valores padrão cobrem toda a identidade do site', () {
      final configuracoes = ConfiguracoesSite.padrao();

      expect(configuracoes.nomeSite, 'Cronos Edital');
      expect(configuracoes.contatoEmail, isNotEmpty);
      expect(configuracoes.planosAtivos, containsAll(planosPermitidos));
      expect(configuracoes.tempoSessaoHoras, greaterThan(0));
      expect(configuracoes.liberacaoAutomatica, isFalse);
      expect(configuracoes.manutencao, isFalse);
    });

    test('lê do banco textos, listas, booleanos e números', () {
      final configuracoes = ConfiguracoesSite.fromMap({
        'nome_site': 'Cronos Edital Premium',
        'contato_email': 'suporte@cronos.test',
        'whatsapp': '+55 11 90000-0000',
        'rodape': 'Rodapé próprio',
        'aviso': 'Manutenção programada',
        'planos_ativos': '30,60',
        'dias_padrao_plano': '60',
        'tempo_sessao_horas': '8',
        'liberacao_automatica': 'true',
        'manutencao': 'true',
        'permitir_auto_cadastro': 'true',
      });

      expect(configuracoes.nomeSite, 'Cronos Edital Premium');
      expect(configuracoes.contatoEmail, 'suporte@cronos.test');
      expect(configuracoes.whatsapp, '+55 11 90000-0000');
      expect(configuracoes.rodape, 'Rodapé próprio');
      expect(configuracoes.aviso, 'Manutenção programada');
      expect(configuracoes.planosAtivos, [30, 60]);
      expect(configuracoes.diasPadraoPlano, 60);
      expect(configuracoes.tempoSessaoHoras, 8);
      expect(configuracoes.liberacaoAutomatica, isTrue);
      expect(configuracoes.manutencao, isTrue);
      expect(configuracoes.permitirAutoCadastro, isTrue);
    });

    test('campo ausente cai no padrão em vez de virar vazio', () {
      final configuracoes = ConfiguracoesSite.fromMap({'nome_site': 'Outro'});

      expect(configuracoes.nomeSite, 'Outro');
      expect(
        configuracoes.contatoEmail,
        ConfiguracoesSite.padrao().contatoEmail,
      );
      expect(configuracoes.planosAtivos, planosPermitidos);
    });

    test('recusa e-mail inválido', () {
      expect(
        () => ConfiguracoesSite.fromMap({'contato_email': 'nao-e-email'}),
        throwsArgumentError,
      );
    });

    test('preserva o plano vitalício na serialização', () {
      final configuracoes = ConfiguracoesSite.fromMap({
        'planos_ativos': '30,60,vitalicio',
        'dias_padrao_plano': 'vitalicio',
      });

      expect(configuracoes.planosAtivos, [30, 60, null]);
      expect(configuracoes.diasPadraoPlano, isNull);

      // Ida e volta: o que foi salvo volta igual.
      final relido = ConfiguracoesSite.fromMap(configuracoes.paraMapa());
      expect(relido.planosAtivos, [30, 60, null]);
      expect(relido.diasPadraoPlano, isNull);
    });

    test('a URL padrão do catálogo não duplica barra', () {
      expect(
        ConfiguracoesSite.padrao().catalogoUrl,
        'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json',
      );
    });

    test('normaliza barra duplicada na URL do catálogo', () {
      final configuracoes = ConfiguracoesSite.fromMap({
        'catalogo_url':
            'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main//catalog.json',
      });

      expect(
        configuracoes.catalogoUrl,
        'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json',
      );
    });

    test('recusa plano fora da lista permitida', () {
      expect(
        () => ConfiguracoesSite.fromMap({'planos_ativos': '30,45'}),
        throwsArgumentError,
      );
    });

    test('recusa dias padrão fora da lista permitida', () {
      expect(
        () => ConfiguracoesSite.fromMap({'dias_padrao_plano': '45'}),
        throwsArgumentError,
      );
    });

    test('recusa duração de sessão fora de 1 a 168 horas', () {
      expect(
        () => ConfiguracoesSite.fromMap({'tempo_sessao_horas': '0'}),
        throwsArgumentError,
      );
      expect(
        () => ConfiguracoesSite.fromMap({'tempo_sessao_horas': '500'}),
        throwsArgumentError,
      );
    });

    test('recusa URL de catálogo fora de HTTPS', () {
      expect(
        () => ConfiguracoesSite.fromMap({
          'catalogo_url': 'http://exemplo.test/c.json',
        }),
        throwsArgumentError,
      );
    });

    test('recusa origem de catálogo que não seja a oficial', () {
      expect(
        () => ConfiguracoesSite.fromMap({
          'catalogo_url': 'https://exemplo.test/catalog.json',
        }),
        throwsArgumentError,
      );
    });

    test('aceita a origem oficial do catálogo premium', () {
      final configuracoes = ConfiguracoesSite.fromMap({
        'catalogo_url':
            'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json',
      });

      expect(
        configuracoes.catalogoUrl,
        'https://raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json',
      );
    });

    test('texto longo é recusado em vez de truncar', () {
      expect(
        () => ConfiguracoesSite.fromMap({'nome_site': 'x' * 200}),
        throwsArgumentError,
      );
      expect(
        () => ConfiguracoesSite.fromMap({'aviso': 'x' * 600}),
        throwsArgumentError,
      );
    });

    test('serializa apenas as chaves conhecidas, sem campos vazios', () {
      final configuracoes = ConfiguracoesSite.fromMap({
        'whatsapp': '+55 11 90000-0000',
      }).paraMapa();

      expect(configuracoes['whatsapp'], '+55 11 90000-0000');
      expect(configuracoes['nome_site'], 'Cronos Edital');
      expect(configuracoes.keys, unorderedEquals(ConfiguracoesSite.chaves));
    });
  });
}
