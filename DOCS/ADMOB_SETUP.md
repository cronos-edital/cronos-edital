# Google AdMob no Cronos Edital

Este documento cobre a infraestrutura base implementada pela issue #75.

## Escopo atual

A integração está habilitada somente no Android.

Motivo: a issue #75 define explicitamente a configuração do App ID no `AndroidManifest.xml`. O plugin `google_mobile_ads` suporta Android e iOS, mas não Web/desktop. O `AdService` usa uma implementação no-op fora do Android para preservar os builds Web e demais plataformas.

A ativação no iOS deve ser feita somente depois de registrar o app iOS no AdMob e configurar `GADApplicationIdentifier` em `ios/Runner/Info.plist`.

## Dependência

A integração usa:

```yaml
google_mobile_ads: ^9.1.0
```

Antes de trabalhar com anúncios:

```bash
flutter pub get
```

## Cadastro no AdMob

O cadastro da conta e do aplicativo é uma etapa externa ao repositório.

No AdMob:

1. criar/usar uma conta AdMob;
2. registrar o aplicativo Android;
3. usar o package name `com.cronosedital.app`;
4. copiar o **App ID** no formato `ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY`;
5. criar os blocos de anúncio necessários nas issues de formato, como banner e interstitial.

Nunca confundir **App ID** (`~`) com **Ad Unit ID** (`/`).

## Debug

Builds debug usam exclusivamente o App ID oficial de teste do Google:

```text
ca-app-pub-3940256099942544~3347511713
```

IDs oficiais úteis para as próximas issues:

```text
Banner Android:       ca-app-pub-3940256099942544/6300978111
Interstitial Android: ca-app-pub-3940256099942544/1033173712
```

Esses IDs ficam centralizados em `lib/servicos/admob_test_ids.dart`.

Não use blocos de anúncio reais durante desenvolvimento. Tráfego inválido pode causar restrições na conta AdMob.

## Release Android

O `AndroidManifest.xml` não contém um ID fixo. Ele usa:

```xml
<meta-data
    android:name="com.google.android.gms.ads.APPLICATION_ID"
    android:value="${ADMOB_APP_ID}" />
```

Para release, `android/app/build.gradle.kts` exige um App ID real. A forma recomendada localmente é informar a variável de ambiente ao executar o build:

```bash
ADMOB_APP_ID='ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY' \
  flutter build apk --release
```

Também é possível fornecer a propriedade Gradle `ADMOB_APP_ID` em um build Gradle direto.

O build release falha explicitamente quando `ADMOB_APP_ID` está ausente. Isso evita publicar uma versão usando o App ID de teste.

## GitHub Actions

Configure no repositório ou no environment de produção:

```text
ADMOB_APP_ID
```

O valor pode ser armazenado como GitHub Actions **Variable** ou **Secret**. Os workflows procuram primeiro `vars.ADMOB_APP_ID` e depois `secrets.ADMOB_APP_ID`.

O App ID não é uma chave privada, mas mantê-lo fora do código separa debug e produção e reduz o risco de publicar um build apontando para o aplicativo AdMob errado.

## Inicialização

`lib/main.dart` inicia o singleton `AdService` sem bloquear a renderização da aplicação.

O serviço:

- é idempotente;
- inicializa `MobileAds.instance.initialize()` apenas no Android;
- não executa o SDK no Web/desktop/iOS enquanto essas plataformas não estiverem configuradas;
- registra falha de inicialização sem impedir o usuário de abrir o app.

As features de banner/interstitial devem depender desse serviço e nunca inicializar o SDK novamente.

## Validação

Validações automatizadas:

```bash
flutter analyze --fatal-warnings --fatal-infos
flutter test
flutter build web --release
flutter build apk --debug
```

A validação automatizada garante configuração e compilação, mas não consegue garantir entrega de inventário de anúncios porque isso depende de rede, dispositivo e configuração da conta AdMob.

A validação manual deve ser feita em emulador/dispositivo Android usando os IDs de teste. As issues #80 e #81 adicionam os primeiros pontos reais de carregamento de banner e interstitial.

## Privacidade e consentimento

Antes de solicitar anúncios de produção, deve existir uma decisão explícita sobre consentimento e requisitos regulatórios aplicáveis, incluindo a User Messaging Platform (UMP) quando necessária.

Inicializar o SDK não equivale a autorizar solicitações de anúncios personalizados antes do fluxo de consentimento adequado.
