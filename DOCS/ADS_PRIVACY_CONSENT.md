# Consentimento e privacidade de anúncios

## Objetivo

O Cronos Edital usa a User Messaging Platform (UMP) do Google para consultar e coletar consentimento antes de solicitar anúncios do Google Mobile Ads quando a plataforma indicar que isso é necessário.

A implementação não mantém uma cópia própria do consentimento como fonte de verdade. O estado usado para liberar anúncios vem de `ConsentInformation.canRequestAds()`.

## Fluxo implementado

Em cada inicialização Android:

1. `AdService.initialize()` inicia o fluxo de consentimento;
2. `AdsConsentService` chama `requestConsentInfoUpdate()`;
3. o app consulta se anúncios já podem ser solicitados;
4. quando necessário, `loadAndShowConsentFormIfRequired()` apresenta a mensagem configurada no AdMob;
5. o estado de consentimento é consultado novamente;
6. o Google Mobile Ads é inicializado;
7. widgets de anúncio só fazem requests quando `AdService.canRequestAds` é `true`.

Quando o SDK exige um ponto de entrada de opções de privacidade, o app mostra a ação **Privacidade dos anúncios** no rodapé. Ela chama `showPrivacyOptionsForm()` e permite ao usuário rever escolhas suportadas pela configuração do AdMob.

## Configuração externa obrigatória

Antes de usar anúncios de produção, a conta AdMob deve possuir a mensagem de privacidade aplicável configurada em **Privacidade e mensagens** para o App ID de `com.cronosedital.app`.

O código do aplicativo não substitui essa configuração no console do AdMob.

## Teste de geografia regulada

O fluxo pode ser exercitado sem tráfego real usando um dispositivo de teste e geografia EEA em builds não-release:

```bash
flutter run \
  --dart-define=ADMOB_UMP_DEBUG_EEA=true \
  --dart-define=ADMOB_UMP_TEST_DEVICE_ID=SEU_TEST_DEVICE_ID
```

`ADMOB_UMP_DEBUG_EEA` é ignorado em release. O identificador usado deve ser o test device ID informado pelo SDK nos logs do dispositivo de desenvolvimento.

## LGPD, GDPR e política de privacidade

A UMP ajuda a coletar e administrar escolhas relacionadas a anúncios, mas não representa por si só uma declaração de conformidade legal.

Antes da publicação, a política de privacidade do aplicativo deve refletir o tratamento de dados realmente realizado e, quando aplicável, informar de forma clara:

- uso do Google Mobile Ads/AdMob e tecnologias relacionadas;
- categorias de dados tratadas pelos SDKs efetivamente habilitados;
- finalidade do tratamento e bases legais aplicáveis ao produto;
- compartilhamento com provedores de publicidade quando ocorrer;
- meios para o usuário exercer direitos e alterar opções de privacidade;
- canal de contato do responsável pelo aplicativo;
- link para informações de privacidade dos provedores utilizados.

A redação final da política e a configuração das mensagens para cada região devem ser revisadas de acordo com a operação real do produto e com orientação jurídica quando necessário.

## Checklist para produção

- configurar a mensagem em **Privacidade e mensagens** no AdMob;
- testar uma instalação limpa em dispositivo registrado para teste;
- testar cenário em que o formulário é obrigatório;
- testar cenário em que nenhuma mensagem é necessária;
- confirmar que nenhum `BannerAd`, interstitial ou outro placement é carregado quando `canRequestAds()` retorna `false`;
- confirmar que **Privacidade dos anúncios** aparece quando `getPrivacyOptionsRequirementStatus()` retorna `required`;
- publicar e vincular uma política de privacidade compatível com o comportamento real do aplicativo;
- usar IDs de teste durante desenvolvimento e validação.
