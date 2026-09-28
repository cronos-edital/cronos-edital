# Premium somente Android

## Decisão

O Cronos Edital não usa backend para validar compras Premium. O app opera somente no Android e consulta o Google Play Billing no dispositivo.

## Fonte de autorização

O app inicia em modo Free. O estado Premium não é salvo em `SharedPreferences` e não é restaurado entre execuções.

Uma compra pode liberar Premium na sessão atual somente quando o `in_app_purchase_android` informar uma `GooglePlayPurchaseDetails` que atenda todos os critérios:

- produto `premium_monthly` ou `premium_yearly`;
- status `purchased` ou `restored`;
- pacote `com.cronosedital.app`;
- `PurchaseStateWrapper.purchased`;
- produto presente na compra retornada pelo Billing Client;
- token de compra e assinatura não vazios.

Na inicialização, `restorePurchases()` consulta o Google Play. Falha de rede, loja indisponível ou resposta não confirmada mantém o app em modo Free.

## Limites de segurança

Esta arquitetura não valida token, expiração, cancelamento ou revogação de forma autoritativa. Um dispositivo comprometido pode alterar o cliente, o armazenamento ou as respostas locais do Billing Client. R8, distribuição exclusiva pela Play Store e Play Integrity podem elevar o custo da adulteração, mas não substituem validação em servidor.

Não registrar tokens de compra, assinaturas ou payloads completos em logs.
