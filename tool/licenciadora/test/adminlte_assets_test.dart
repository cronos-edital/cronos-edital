import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('painel referencia AdminLTE e Bootstrap locais sem CDN', () {
    final index = File('web/index.html').readAsStringSync();

    expect(index, contains('/vendor/bootstrap/bootstrap.min.css'));
    expect(index, contains('/vendor/adminlte/adminlte.min.css'));
    expect(index, contains('/vendor/bootstrap/bootstrap.bundle.min.js'));
    expect(index, contains('/vendor/adminlte/adminlte.min.js'));
    expect(index, isNot(contains('http://cdn')));
    expect(index, isNot(contains('https://cdn')));
    expect(index, isNot(contains('cdn.jsdelivr')));
    expect(index, isNot(contains('cdnjs')));

    // Toda folha de estilo e script do painel é local: `href`/`src` só podem
    // apontar para caminhos do próprio host, dados inline ou âncoras.
    final remotos = RegExp(
      r'(?:href|src)="(?!/|data:|#)([^"]+)"',
    ).allMatches(index).map((m) => m.group(1)).toList();
    expect(remotos, isEmpty, reason: 'referência remota: $remotos');
    expect(File('web/vendor/bootstrap/bootstrap.min.css').existsSync(), isTrue);
    expect(
      File('web/vendor/bootstrap/bootstrap.bundle.min.js').existsSync(),
      isTrue,
    );
    expect(File('web/vendor/adminlte/adminlte.min.css').existsSync(), isTrue);
    expect(File('web/vendor/adminlte/adminlte.min.js').existsSync(), isTrue);
  });

  test('a CSP permite imagens inline usadas pelo AdminLTE', () {
    final servidor = File(
      'bin/ferramenta_gerar_licenca.dart',
    ).readAsStringSync();

    expect(servidor, contains("img-src 'self' data:"));
  });

  test('arquivos locais do painel não são encaminhados ao catálogo', () {
    final servidor = File(
      'bin/ferramenta_gerar_licenca.dart',
    ).readAsStringSync();

    expect(servidor, contains("/vendor/"));
    expect(
      servidor,
      contains("caminho.startsWith('/vendor/')"),
      reason: 'o proxy de editais não deve capturar assets locais',
    );
  });

  test('o painel usa a estrutura de layout do AdminLTE', () {
    final index = File('web/index.html').readAsStringSync();

    for (final classe in [
      'app-wrapper',
      'app-header',
      'app-sidebar',
      'sidebar-wrapper',
      'sidebar-menu',
      'app-main',
      'app-content-header',
      'app-content',
      'app-footer',
    ]) {
      expect(index, contains(classe), reason: 'falta a estrutura $classe');
    }
    expect(index, contains('data-lte-toggle="sidebar"'));
    expect(index, contains('data-lte-toggle="treeview"'));
  });

  test('o menu lateral expõe as áreas de login, admin e assinante', () {
    final index = File('web/index.html').readAsStringSync();

    for (final rota in [
      '#/login',
      '#/admin/novo',
      '#/admin/usuarios',
      '#/admin/editais',
      '#/admin/configuracoes',
      '#/admin/cadastro-editais',
      '#/user/licenca',
      '#/user/editais',
    ]) {
      expect(index, contains(rota), reason: 'menu sem a rota $rota');
    }
    for (final item in [
      'Entrar',
      'Novo usuário',
      'Usuários',
      'Editais Premium',
      'Minha licença',
      'Configurações',
      'Cadastrar edital',
    ]) {
      expect(index, contains(item), reason: 'menu sem o item $item');
    }
  });

  test('o painel não mantém a marcação do layout anterior', () {
    final index = File('web/index.html').readAsStringSync();

    expect(index, isNot(contains('class="app-shell"')));
    expect(index, isNot(contains('tab-list')));
    expect(index, isNot(contains('class="hero"')));
  });

  test('a imagem do edital não é codificada duas vezes', () {
    final script = File('web/app.js').readAsStringSync();

    expect(script, isNot(contains('encodeURI(edital.imagem)')));
    expect(script, contains('caminhoAsset(edital.imagem)'));
  });

  test(
    'o painel tem os formulários de configuração e de cadastro de editais',
    () {
      final index = File('web/index.html').readAsStringSync();

      for (final id in [
        'config-form',
        'config-nome-site',
        'config-descricao',
        'config-contato-email',
        'config-whatsapp',
        'config-rodape',
        'config-aviso',
        'config-planos-ativos',
        'config-dias-padrao-plano',
        'config-tempo-sessao-horas',
        'config-liberacao-automatica',
        'config-manutencao',
        'config-permitir-auto-cadastro',
        'edital-form',
        'edital-titulo',
        'edital-orgao',
        'edital-banca',
        'edital-cargo',
        'edital-ano',
        'edital-descricao',
        'edital-pasta',
        'edital-arquivo',
        'edital-imagem',
        'edital-premium',
        'edital-cadastrados',
      ]) {
        expect(index, contains('id="$id"'), reason: 'falta o campo #$id');
      }
    },
  );

  test('a lista de assinantes tem diálogo de edição', () {
    final index = File('web/index.html').readAsStringSync();
    final script = File('web/app.js').readAsStringSync();

    for (final id in [
      'editar-assinante',
      'editar-nome',
      'editar-email',
      'editar-senha',
      'editar-plano',
      'editar-ativo',
    ]) {
      expect(index, contains('id="$id"'), reason: 'falta o campo #$id');
    }
    expect(
      script,
      contains('/api/admin/usuarios/\${assinanteEmEdicao.id}'),
      reason: 'a edição precisa chamar a rota de atualização do assinante',
    );
    expect(script, contains("method: 'PUT'"));
  });
}
