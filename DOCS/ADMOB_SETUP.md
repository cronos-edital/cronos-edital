# Google AdMob no Cronos Edital

Este documento cobre a infraestrutura base implementada pela issue #75 e a configuração de IDs usada pelos placements de anúncios.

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
5. criar o bloco de banner e copiar o respectivo **Ad Unit ID**;
6. criar um bloco **Interstitial** e copiar o respectivo **Ad Unit ID**.

Nunca confundir **App ID** (`~`) com **Ad Unit ID** (`/`). Banner e interstitial também precisam de Ad Unit IDs distintos.

## Debug

Builds debug usam exclusivamente o App ID oficial de teste do Google:

```text
ca-app-pub-3940256099942544~3347511713
```

IDs oficiais úteis:

```text
Banner Android:       ca-app-pub-3940256099942544/6300978111
Interstitial Android: ca-app-pub-3940256099942544/1033173712
```

Esses IDs ficam centralizados em `lib/servicos/admob_test_ids.dart`.

Não use blocos de anúncio reais durante desenvolvimento. Tráfego inválido pode causar restrições na conta AdMob.

## Release Android

O `AndroidManifest.xml` não contém um App ID fixo. Ele usa:

```xml
<meta-data
    android:name="com.google.android.gms.ads.APPLICATION_ID"
    android:value="${ADMOB_APP_ID}" />
```

Para release são necessárias três configurações distintas:

- `ADMOB_APP_ID`: identifica o aplicativo no SDK e alimenta o placeholder do Manifest;
- `ADMOB_BANNER_AD_UNIT_ID`: identifica o bloco de banner usado pela issue #80;
- `ADMOB_INTERSTITIAL_AD_UNIT_ID`: identifica o bloco interstitial usado pela issue #81.

Exemplo local:

```bash
ADMOB_APP_ID='ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY' \
ADMOB_BANNER_AD_UNIT_ID='ca-app-pub-XXXXXXXXXXXXXXXX/BBBBBBBBBB' \
ADMOB_INTERSTITIAL_AD_UNIT_ID='ca-app-pub-XXXXXXXXXXXXXXXX/IIIIIIIIII' \
  flutter build apk --release \
  --dart-define=ADMOB_BANNER_AD_UNIT_ID="$ADMOB_BANNER_AD_UNIT_ID" \
  --dart-define=ADMOB_INTERSTITIAL_AD_UNIT_ID="$ADMOB_INTERSTITIAL_AD_UNIT_ID"
```

Também é possível fornecer a propriedade Gradle `ADMOB_APP_ID` em um build Gradle direto. Os Ad Unit IDs são compilados pelo Flutter por `--dart-define` e não devem cair silenciosamente para IDs de teste em release.

Os workflows de release falham quando `ADMOB_APP_ID`, `ADMOB_BANNER_AD_UNIT_ID` ou `ADMOB_INTERSTITIAL_AD_UNIT_ID` estão ausentes. Isso evita publicar uma versão com placements de produção incompletos ou usando configuração de teste.

## GitHub Actions

Configure no repositório ou no environment de produção:

```text
ADMOB_APP_ID
ADMOB_BANNER_AD_UNIT_ID
ADMOB_INTERSTITIAL_AD_UNIT_ID
```

Os valores podem ser armazenados como GitHub Actions **Variables** ou **Secrets**. Os workflows procuram primeiro `vars.<NOME>` e depois `secrets.<NOME>`.

App ID e Ad Unit IDs não são chaves privadas, mas mantê-los fora do código separa debug e produção e reduz o risco de publicar um build apontando para o aplicativo ou placement AdMob errado.

## Inicialização

`lib/main.dart` inicia o singleton `AdService` sem bloquear a renderização da aplicação.

O serviço:

- é idempotente;
- executa o fluxo UMP antes de liberar solicitações de anúncios;
- inicializa `MobileAds.instance.initialize()` apenas no Android;
- pré-carrega o interstitial somente quando há consentimento para solicitar anúncios e o usuário é Free;
- descarta o interstitial carregado quando o usuário se torna Premium ou o consentimento deixa de permitir anúncios;
- recarrega o próximo interstitial após fechamento ou falha de exibição;
- não executa o SDK no Web/desktop/iOS enquanto essas plataformas não estiverem configuradas;
- registra falha de inicialização sem impedir o usuário de abrir o app.

O `InterstitialAdHost`, ligado globalmente ao `MaterialApp`, aguarda 800 ms antes da tentativa inicial e repete a tentativa quando o app entra em `AppLifecycleState.resumed`. O `AdService` aplica uma guarda curta após o fechamento para impedir que o próprio anúncio provoque um ciclo de `resume` e uma nova exibição imediata.

Banner e interstitial dependem do mesmo serviço e nunca inicializam o SDK novamente.

## Validação

Validações automatizadas:

```bash
flutter analyze --fatal-warnings --fatal-infos
flutter test
flutter build web --release
flutter build apk --debug
```

A validação automatizada garante configuração e compilação, mas não consegue garantir entrega de inventário de anúncios porque isso depende de rede, dispositivo e configuração da conta AdMob.

A validação manual deve ser feita em emulador/dispositivo Android usando os IDs de teste. Para produção, valide separadamente banner e interstitial com os respectivos Ad Unit IDs cadastrados no AdMob.

## Privacidade e consentimento

A issue #84 implementa a User Messaging Platform (UMP) antes das solicitações de anúncios. O estado usado para liberar placements vem de `ConsentInformation.canRequestAds()` e não de uma flag local criada pelo app.

Consulte `DOCS/ADS_PRIVACY_CONSENT.md` para configuração, teste de geografia, opções de privacidade e checklist de produção.
