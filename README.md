# Cronos Edital

**Cronos Edital** é um aplicativo Flutter, gratuito e de código aberto, para organizar a preparação para concursos públicos a partir do edital, reunindo planejamento, execução dos estudos e acompanhamento de desempenho em um único lugar.

> Organize seu edital. Evolua seus estudos.

## Resumo

Cronos Edital é um app **local-first e 100% gratuito** para preparação para concursos públicos.
Transforma edital em matérias, tópicos, cronograma, sessões de estudo, revisões,
simulados e indicadores de desempenho. Todos os dados ficam em SQLite no próprio
aparelho — não há servidor, conta de usuário, assinatura ou anúncio.

O app não distribui editais prontos: você cadastra o seu, manualmente ou
colando o JSON gerado por uma IA a partir de um prompt pronto que o próprio
app fornece (veja "Cadastrar edital com ajuda de IA" abaixo).

## Objetivo

O projeto foi pensado para transformar o edital em um plano de estudo prático e mensurável. A proposta é permitir que o usuário acompanhe matérias, tópicos, sessões de estudo, revisões, simulados e evolução sem depender de múltiplas ferramentas.

## Funcionalidades atuais

- cadastro e gerenciamento de concursos e editais (manual ou assistido por IA);
- organização de matérias e conteúdos do edital;
- cronograma de estudos;
- cronômetro de estudo e registro de sessões;
- histórico de estudos;
- acompanhamento de progresso e estatísticas por concurso;
- banco de questões próprio e simulados cronometrados;
- dashboard de desempenho;
- flashcards com revisão espaçada;
- importação de conteúdo para flashcards;
- biblioteca de materiais;
- backup/restauração local dos dados;
- suporte a tema claro e escuro;
- persistência local com SQLite;
- funciona offline, sem conta nem servidor. Única exceção: no cadastro de edital, os botões "Buscar na Internet" (ícone do órgão pela Wikipédia e valor do cargo por busca na web) só acessam a rede quando você toca neles e enviam apenas o nome do órgão/cargo.
- Sincronização opcional (desligada por padrão): se você conectar sua conta Google em Mais → Sincronização, o app grava seus dados numa pasta oculta do SEU Google Drive (escopo `drive.appdata`, que não dá acesso a nenhum outro arquivo seu) para manter celular e computador iguais. Os PDFs, EPUBs e notas da Biblioteca também acompanham a sincronização (até 50 MB cada, comprimidos quando compensa; o arquivo só é baixado quando você o abre ou pede para baixar todos), assim como os links. Vídeos do aparelho não são enviados. Em vez do Google, você pode apontar para um servidor WebDAV seu (Nextcloud, ownCloud etc.): os arquivos vão para a pasta `CronosEdital` desse servidor. Não há servidor do projeto no meio. Desconectar revoga a permissão do Google ou apaga as credenciais do WebDAV guardadas no aparelho.

## Cadastrar edital com ajuda de IA

Na tela de cadastro de edital, o botão **"Ver prompt pronto pra IA"** mostra um
texto pra você copiar e colar em qualquer IA de texto (ChatGPT, Claude, Gemini
etc.) junto com o PDF ou texto do edital. A IA devolve um JSON com matérias,
tópicos e subtópicos, que você cola de volta na mesma tela pra importar —
tudo processado localmente, sem o app enviar nada pra lugar nenhum.

## Stack

- **Flutter**
- **Dart**
- **SQLite / sqflite**
- **SharedPreferences**
- **Material 3**
- **GitLab CI/CD**

## Estrutura principal

```text
lib/
├── controllers/   # coordenação de estado e regras das telas
├── db/            # persistência e acesso ao SQLite
├── servicos/      # regras de negócio e integrações
├── telas/         # telas e fluxos da aplicação
├── utils/         # utilitários compartilhados
├── widgets/       # componentes reutilizáveis
├── app_theme.dart # identidade visual e temas
└── main.dart      # bootstrap da aplicação
```

## Executando o projeto

```bash
flutter pub get
flutter run
```

## Qualidade e testes

Antes de gerar uma nova versão:

```bash
flutter analyze
flutter test
```

## Ambiente local reproduzível

Artefatos gerados não devem ser compartilhados entre usuário local e Docker.
Se `flutter analyze`, `flutter test` ou `dart pub get` falharem por permissão
em `.dart_tool/`, `build/` ou `windows/flutter/ephemeral/`, apague somente os
artefatos gerados e recrie-os como seu usuário:

```bash
flutter clean
rm -rf windows/flutter/ephemeral
flutter pub get
flutter analyze
flutter test
```

Não execute `sudo flutter`, `sudo dart` ou `sudo docker compose` no diretório
do repositório. Ao rodar uma imagem de CI que monta o checkout, use o UID/GID
atual para que os caches e arquivos gerados continuem pertencendo ao usuário:

```bash
docker run --rm --user "$(id -u):$(id -g)" \
  -v "$PWD:/workspace" -w /workspace \
  henrique/flutter-android-ci:3.44.9-android-sdk \
  bash -lc 'flutter pub get && flutter analyze --fatal-warnings --fatal-infos && flutter test'
```

## Build Android

```bash
flutter build apk --release
```

O APK será gerado na pasta padrão de saída do Flutter em `build/app/outputs/flutter-apk/`.
Pra gerar uma build assinada, veja [`DOCS/ANDROID_RELEASE_SIGNING.md`](DOCS/ANDROID_RELEASE_SIGNING.md)
— você vai precisar da sua própria keystore, o repositório não inclui nenhuma.

## Documentação operacional

- [`DOCS/ANDROID_RELEASE_SIGNING.md`](DOCS/ANDROID_RELEASE_SIGNING.md): assinatura e variáveis da release Android;
- [`DOCS/ISSUE_44_PROCESSO_RELEASE.md`](DOCS/ISSUE_44_PROCESSO_RELEASE.md): processo de release e rollback;
- [`CHANGELOG.md`](CHANGELOG.md): histórico de mudanças.

## Contribuindo

Esse é um projeto de código aberto mantido nas horas vagas. Issues, PRs e
sugestões são bem-vindos. Veja [`CONTRIBUTING.md`](CONTRIBUTING.md) antes de
abrir um PR.

## Licença

Distribuído sob a licença MIT — veja [`LICENSE`](LICENSE).

## Direção atual do projeto

O Cronos Edital está em processo de evolução arquitetural. O foco atual é reduzir o acoplamento entre interface, estado e persistência, quebrar telas grandes em componentes menores e consolidar regras de negócio em controllers e services reutilizáveis.

As mudanças devem preservar os dados locais existentes e priorizar refatorações incrementais, testáveis e de baixo risco.

## Princípios do projeto

- experiência simples para quem estuda diariamente;
- organização orientada ao edital;
- dados locais como fonte principal da aplicação;
- gratuito, sem anúncios e sem conta de usuário;
- evolução incremental da arquitetura;
- componentes reutilizáveis;
- código legível e testável;
- preservação dos dados do usuário durante refatorações.

## Status

Projeto em desenvolvimento ativo.
