import 'package:flutter/material.dart';

/// Política de Privacidade e Termos de Uso como texto local no app.
///
/// O app não tem servidor, conta de usuário nem coleta de dados -- por
/// isso o texto fica embutido aqui, sem depender de nenhum domínio
/// externo que possa sair do ar.
class TelaPaginaLegal extends StatelessWidget {
  const TelaPaginaLegal({super.key, required this.titulo, required this.corpo});

  final String titulo;
  final String corpo;

  static const String privacidade = '''
Última atualização: 2026.

O Cronos Edital é um aplicativo local: ele não tem servidor, não exige
conta de usuário e não envia os dados que você cadastra (editais,
matérias, questões, sessões de estudo, simulados) para nenhum lugar.
Tudo fica salvo no banco de dados local (SQLite) do seu próprio
aparelho.

O app não coleta, não vende e não compartilha dados pessoais com
terceiros, porque não tem onde guardá-los fora do seu aparelho.

Backup: se você usar a função de backup do Banco de Questões, o
arquivo gerado fica no armazenamento do seu aparelho e só sai dele se
você mesmo escolher compartilhá-lo (ex.: enviando pro seu Google
Drive pelo menu de compartilhamento do Android).

Permissões do Android: o app pode pedir acesso a arquivos (pra
importar/exportar questões e backups) e armazenamento. Nenhuma dessas
permissões é usada pra enviar dados a servidores externos.

Se você desinstalar o app, todos os dados salvos localmente são
apagados junto, conforme o comportamento padrão do Android.
''';

  static const String termos = '''
Última atualização: 2026.

O Cronos Edital é um software livre e de código aberto, distribuído
gratuitamente sob a licença MIT. Use por sua conta e risco: o
aplicativo é fornecido "como está", sem garantias de qualquer tipo.

O app não vende nenhum recurso, não tem assinatura e não exibe
anúncios. Nenhuma funcionalidade fica bloqueada atrás de pagamento.

O conteúdo dos editais, questões e materiais que você cadastra é de
sua responsabilidade -- o app não fornece, não licencia e não
verifica esse conteúdo.

O código-fonte está disponível publicamente; veja o arquivo LICENSE
do repositório para os termos exatos de uso, cópia e distribuição.
''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(titulo)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Text(corpo),
      ),
    );
  }
}
