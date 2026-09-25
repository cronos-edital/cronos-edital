# Issue #32 — Hardening Android de backup, R8 e artefatos

## Objetivo

Registrar e validar os controles de produção do Android relacionados a backup/restore, minification, dependências transitivas e inspeção do APK/AAB final.

## Política de backup e restore

O Cronos Edital mantém dados de domínio no SQLite e estado local em `SharedPreferences`. Esses dados não devem ser restaurados automaticamente pelo mecanismo de backup do Android, porque uma restauração parcial ou fora de contexto pode misturar estado de uma instalação anterior com o estado atual do aplicativo.

A política adotada é:

- `android:allowBackup="false"` no `AndroidManifest.xml`;
- `backup_rules.xml` exclui todos os domínios locais relevantes para versões antigas do mecanismo de backup;
- `data_extraction_rules.xml` exclui banco, preferências e arquivos tanto de cloud backup quanto de device transfer;
- dados de assinatura Premium não são tratados como prova autoritativa apenas por estado restaurado localmente; o entitlement é reconciliado com a loja;
- migrações próprias do aplicativo continuam responsáveis por preservar dados compatíveis dentro da mesma instalação.

Essa política é intencional. Se no futuro houver backup/exportação do usuário, ele deve ser implementado pelo próprio aplicativo com formato versionado e validação explícita, não liberando backup genérico do Android por conveniência.

## R8 e shrinking

O build `release` mantém:

- `isMinifyEnabled = true`;
- `isShrinkResources = true`;
- `proguard-android-optimize.txt`;
- `android/app/proguard-rules.pro` com regras específicas do Flutter e somente os `dontwarn` necessários para referências opcionais do Play Core.

O workflow de release exige que `build/app/outputs/mapping/release/mapping.txt` exista e não esteja vazio. Isso funciona como evidência de que o R8/minification realmente foi executado no artefato produzido.

O arquivo de mapping não é publicado como asset da release, pois ele permite reverter nomes ofuscados e deve permanecer restrito ao ambiente de build/diagnóstico.

## Auditoria de dependências transitivas

A release gera dois relatórios sem adicionar nova dependência ao projeto:

1. `release-metadata/flutter-dependencies.json`
   - produzido por `flutter pub deps --json`;
   - inclui dependências Dart/Flutter diretas e transitivas resolvidas.

2. `release-metadata/android-release-runtime-dependencies.txt`
   - produzido por `./gradlew app:dependencies --configuration releaseRuntimeClasspath`;
   - registra a árvore Android/JVM realmente resolvida para o runtime de release.

Os dois arquivos:

- precisam existir e ser não vazios para a publicação continuar;
- entram em `SHA256SUMS.txt` e em `provenance.json`;
- são publicados junto do APK/AAB na GitHub Release;
- complementam o `Dependency Review` executado em pull requests.

Esses arquivos são relatórios de dependências, não um SBOM CycloneDX/SPDX formal. O critério atual exige dependências transitivas auditáveis; adotar um formato SBOM padronizado pode ser feito posteriormente se houver consumidor concreto para ele.

## Inspeção do artefato final

`tool/verify_android_artifact.sh` valida o APK efetivamente empacotado e falha a release se encontrar:

- `android:allowBackup` diferente de `false`;
- ausência das referências compiladas de `fullBackupContent` e `dataExtractionRules`;
- APK `debuggable`;
- `usesCleartextTraffic=true`;
- `applicationId` diferente de `com.cronosedital.app`;
- APK/AAB ausente ou vazio.

Além disso, o workflow verifica:

- certificado do keystore antes do build;
- assinatura do APK com `apksigner` após o build;
- existência do mapping do R8;
- SHA-256 dos artefatos e relatórios publicados.

## Validação de instalação e upgrade

Após uma release que altere regras de shrinking, backup ou plugins Android, validar em dispositivo real:

1. instalar uma versão release anterior assinada com o mesmo certificado;
2. criar dados representativos no aplicativo;
3. instalar a nova versão por cima, sem desinstalar;
4. confirmar que o aplicativo abre normalmente e os dados da instalação permanecem íntegros;
5. navegar pelas telas que usam plugins Android, especialmente anúncios, compra Premium, arquivos e banco;
6. fechar e reabrir o aplicativo;
7. confirmar que nenhum crash de classe removida/obfuscada ocorre.

A instalação limpa também deve ser exercitada para distinguir problema de upgrade de problema de bootstrap.

## Arquivos relacionados

- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/res/xml/backup_rules.xml`
- `android/app/src/main/res/xml/data_extraction_rules.xml`
- `android/app/build.gradle.kts`
- `android/app/proguard-rules.pro`
- `tool/verify_android_artifact.sh`
- `tool/generate_dependency_reports.sh`
- `.github/workflows/dependency-review.yml`
- `.github/workflows/release.yml`
- `test/android_security_config_test.dart`
