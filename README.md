# Cronos Edital

**Cronos Edital** é um aplicativo Flutter para organizar a preparação para concursos públicos a partir do edital, reunindo planejamento, execução dos estudos e acompanhamento de desempenho em um único lugar.

> Organize seu edital. Evolua seus estudos.

## Resumo

Cronos Edital é aplicativo local-first para preparação para concursos públicos.
Transforma edital em matérias, tópicos, cronograma, sessões de estudo, revisões,
simulados e indicadores de desempenho. O projeto usa Flutter e mantém os dados
do usuário em SQLite no dispositivo.

O repositório também contém fluxos de monetização com AdMob e compras no app,
controle de acesso por dispositivo, testes de regressão e CI/CD no GitLab para
análise, testes, builds web/Android e publicação de releases Android assinadas.

## Objetivo

O projeto foi pensado para transformar o edital em um plano de estudo prático e mensurável. A proposta é permitir que o usuário acompanhe matérias, tópicos, sessões de estudo, revisões, simulados e evolução sem depender de múltiplas ferramentas.

## Funcionalidades atuais

- cadastro e gerenciamento de concursos e editais;
- organização de matérias e conteúdos do edital;
- cronograma de estudos;
- cronômetro de estudo e registro de sessões;
- histórico de estudos;
- acompanhamento de progresso e estatísticas por concurso;
- simulados e dashboard de desempenho;
- flashcards com revisão espaçada;
- importação de conteúdo para flashcards;
- biblioteca de materiais;
- suporte a tema claro e escuro;
- persistência local com SQLite;
- funcionamento orientado a dados locais;
- controle de licença por dispositivo.

## Stack

- **Flutter**
- **Dart**
- **SQLite / sqflite**
- **SharedPreferences**
- **Material 3**
- **AdMob e in-app purchases**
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
rm -rf windows/flutter/ephemeral tool/licenciadora/.dart_tool
flutter pub get
(cd tool/licenciadora && dart pub get)
flutter analyze
flutter test
(cd tool/licenciadora && dart analyze --fatal-warnings --fatal-infos && dart test)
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

Builds Android de release com monetização exigem a configuração de `ADMOB_APP_ID`. Consulte [`DOCS/ADMOB_SETUP.md`](DOCS/ADMOB_SETUP.md) antes de gerar ou publicar uma versão.

## Documentação operacional

- [`DOCS/ANDROID_RELEASE_SIGNING.md`](DOCS/ANDROID_RELEASE_SIGNING.md): assinatura e variáveis da release Android;
- [`DOCS/ADMOB_SETUP.md`](DOCS/ADMOB_SETUP.md): configuração de anúncios;
- [`DOCS/ADS_PRIVACY_CONSENT.md`](DOCS/ADS_PRIVACY_CONSENT.md): consentimento de anúncios;
- [`DOCS/ISSUE_44_PROCESSO_RELEASE.md`](DOCS/ISSUE_44_PROCESSO_RELEASE.md): processo de release e rollback;
- [`CHANGELOG.md`](CHANGELOG.md): histórico de mudanças.

## Direção atual do projeto

O Cronos Edital está em processo de evolução arquitetural. O foco atual é reduzir o acoplamento entre interface, estado e persistência, quebrar telas grandes em componentes menores e consolidar regras de negócio em controllers e services reutilizáveis.

As mudanças devem preservar os dados locais existentes e priorizar refatorações incrementais, testáveis e de baixo risco.

## Princípios do projeto

- experiência simples para quem estuda diariamente;
- organização orientada ao edital;
- dados locais como fonte principal da aplicação;
- evolução incremental da arquitetura;
- componentes reutilizáveis;
- código legível e testável;
- preservação dos dados do usuário durante refatorações.

## Status

Projeto em desenvolvimento ativo.
