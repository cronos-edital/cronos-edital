# Migração do identificador do aplicativo

O identificador oficial do Cronos Edital foi alterado para:

```text
com.cronosedital.app
```

Essa alteração substitui o identificador anterior em Android, iOS, validação de artefatos, regras de ProGuard, documentação e verificações automatizadas.

## Android

O projeto usa agora:

```kotlin
namespace = "com.cronosedital.app"
applicationId = "com.cronosedital.app"
```

A `MainActivity` está em:

```text
android/app/src/main/kotlin/com/cronosedital/app/MainActivity.kt
```

O script `tool/verify_android_artifact.sh` também exige esse `applicationId` nos artefatos de release.

## iOS

O Bundle Identifier do target principal foi alterado para:

```text
com.cronosedital.app
```

Os targets de teste usam:

```text
com.cronosedital.app.RunnerTests
```

## Impacto de identidade e atualização

Trocar `applicationId`/Bundle Identifier muda a identidade do aplicativo para as lojas e para o sistema operacional.

Consequências:

- uma instalação Android com o identificador anterior não é atualizada automaticamente pelo novo pacote;
- Android pode tratar os dois identificadores como aplicativos diferentes;
- SQLite, SharedPreferences e demais dados privados ficam em sandboxes diferentes;
- no iOS, o novo Bundle Identifier também representa uma identidade de aplicativo diferente;
- Google Play, App Store, AdMob e demais integrações devem usar `com.cronosedital.app` daqui em diante.

Se o identificador anterior nunca foi publicado em produção, a mudança deve ser consolidada antes do primeiro cadastro nas lojas.

## AdMob

Ao registrar o aplicativo Android no AdMob, use:

```text
com.cronosedital.app
```

O App ID retornado pelo AdMob continua sendo configurado separadamente na variável `ADMOB_APP_ID` dos builds de release.

## Validação

O arquivo `test/app_identity_test.dart` protege a configuração e falha se o identificador anterior for reintroduzido nos principais pontos versionados.
