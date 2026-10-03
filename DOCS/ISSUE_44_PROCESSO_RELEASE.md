# Issue #44 — processo de release, changelog e rollback

## Objetivo

Formalizar a entrega Android do Cronos Edital com um fluxo único, previsível e recuperável após CI verde na `main`.

## Fluxo implementado

1. A mudança é desenvolvida em branch e validada por pull request.
2. `.github/workflows/ci.yml` executa validações de repositório, formatação dos arquivos Dart alterados, `flutter analyze`, testes, build Web release, build Android debug e limite de tamanho do APK.
3. Depois do merge, o mesmo CI roda na `main`.
4. `.github/workflows/release.yml` é acionado somente quando esse CI da `main` conclui com sucesso, ou manualmente por `workflow_dispatch`.
5. O workflow de release usa exatamente o SHA validado. Se a `main` já tiver avançado, a execução antiga é ignorada.
6. Alterações em `lib/`, `android/`, `assets/`, `pubspec.yaml` ou `pubspec.lock` são consideradas distribuíveis.
7. Para uma mudança distribuível, é calculada a próxima versão patch SemVer.
8. O release valida secrets, keystore e certificado antes do build.
9. APK e AAB são compilados com a versão calculada. O build emite heartbeat periódico para evitar longos períodos sem saída.
10. Os artefatos são inspecionados e a assinatura do APK é validada.
11. São gerados `SHA256SUMS.txt` e `provenance.json`.
12. Somente depois de todo o build e validação concluírem a GitHub Release é criada com a tag correspondente e os assets.
13. Se a mesma versão já existir por uma publicação parcial, os assets são reenviados com `--clobber` sem mover a tag.

## Versionamento

O fluxo automático incrementa apenas o patch da maior tag SemVer existente. Mudanças que precisem de incremento de `MAJOR` ou `MINOR` devem ser tratadas explicitamente antes da publicação automática.

A versão calculada é usada no APK/AAB por `--build-name`. O `build-number` usa o número da execução do GitHub Actions.

## Workflows ativos

- `.github/workflows/ci.yml`: valida pull requests e pushes para `main`.
- `.github/workflows/release.yml`: único fluxo de build e publicação Android.
- `.github/workflows/dependency-review.yml`: auditoria independente de dependências em pull requests.
- `.github/workflows/cleanup-merged-branches.yml`: manutenção independente de branches já mescladas.

Os antigos `.github/workflows/auto-release.yml` e `.github/workflows/android-release.yml` foram removidos. Não existe mais workflow de release disparando outro workflow nem dois gatilhos concorrentes para a mesma versão.

## Toolchain Android

- Flutter: `3.44.9`;
- Java: `17`;
- Android Gradle Plugin: `8.11.1`;
- Gradle Wrapper: `8.14.5`;
- Kotlin Android: `2.2.20`;
- `org.gradle.vfs.watch=false` para evitar o watcher que causou `Already watching path` nos builds de release.

## Pré-requisitos do GitHub

O repositório deve manter:

- environment `production`;
- secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD`;
- variável `ANDROID_RELEASE_CERT_SHA256` ou secret equivalente;
- `ADMOB_APP_ID` e `ADMOB_BANNER_AD_UNIT_ID` configurados.

O keystore é reconstruído apenas durante o job e removido ao final.

## Recuperação de falha

Falha antes da etapa `Publish GitHub Release` não cria uma nova tag. A execução pode ser repetida sem consumir versão.

Se a publicação final tiver criado a release/tag mas algum asset estiver incompleto, uma nova execução no mesmo commit detecta a tag existente e reenvia os assets com `--clobber`.

Nunca mover nem recriar tags publicadas.

## Rollback operacional

1. Identifique a versão, commit e `provenance.json` da release problemática.
2. Não force-push em `main` e não mova a tag.
3. Corrija por novo commit ou `git revert`.
4. Após CI verde da correção na `main`, o pipeline cria a próxima versão patch.
5. Se necessário, suspenda temporariamente o environment `production`.

## Checks de aceite

- CI da `main` precisa concluir com sucesso antes da release automática;
- mudança não distribuível não cria versão Android;
- ausência de assinatura ou AdMob de produção bloqueia publicação;
- APK com certificado inesperado não é publicado;
- falha de build ou inspeção não cria nova tag;
- não existem workflows Android concorrentes;
- release contém `cronoseditais.apk`, `app-release.aab`, `SHA256SUMS.txt` e `provenance.json`;
- publicação parcial pode ser repetida de forma idempotente.
