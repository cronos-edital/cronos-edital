# Issue #31 — Licenciamento contra adulteração

## Status

Este documento descreve o modelo legado de licenciamento por chave e é mantido como registro histórico da decisão técnica da issue #31.

A issue #82 descontinuou o antigo `LicencaService`, seu código de licença, fingerprint e a decisão de acesso baseada nesses dados. Posteriormente, o aplicativo passou a oferecer uma licença offline assinada, vinculada a um código aleatório por instalação; ela é um fluxo Premium separado e não restaura o licenciamento legado.

## Modelo atual

O acesso básico ao Cronos Edital é **Free por padrão**. A ausência de assinatura não bloqueia a abertura do aplicativo.

O estado de acesso é centralizado em `PremiumGate`:

- `false`: usuário Free;
- `true`: usuário com entitlement Premium reconhecido;
- anúncios e limites Free consultam o mesmo estado reativo;
- um booleano persistido localmente não autoriza Premium.

As assinaturas da loja usam `in_app_purchase`; o cliente só reconhece uma compra atual confirmada pelo Google Play. A interface para os planos mensal e anual é o `PaywallSheet`.

O fluxo offline persiste apenas o token assinado e o código aleatório da instalação. A cada inicialização, o token é verificado pela chave pública, precisa corresponder ao código atual, conter produtos e não estar expirado antes de conceder Premium.

## Migração do legado

A migração da #82 remove do aplicativo:

- `LicencaService`;
- `TelaLicenca`;
- geração e validação de fingerprint;
- chave pública e validação Ed25519 do formato legado de licença;
- testes da política de validade da licença antiga;
- tratamento especial de `ct_licenca_codigo` no `AppStorage`.

No bootstrap, `LegacyLicenseCleanup` remove somente as chaves antigas de licenciamento:

- `ct_licenca_codigo`;
- `ct_licenca_validada`;
- `ct_licenca_ultimo_relogio`;
- `ct_licenca_identificador_web`.

A limpeza ocorre em `SharedPreferences` e em `app_settings` no SQLite. Coleções de concursos, matérias, sessões, questões e demais dados de domínio não participam dessa limpeza.

## Segurança do Premium

O antigo modelo client-side não é fonte de entitlement Premium. Compras da loja são reconciliadas com o Google Play no dispositivo; sem backend, isso não valida autoritativamente expiração, cancelamento ou revogação contra a API da loja. A licença offline assinada resiste à modificação simples do token, mas não permite revogação online e depende do relógio do dispositivo para expiração. Quando o modelo comercial exigir garantias contra cliente modificado, a validação deve ser server-side.

As bibliotecas `crypto` e `cryptography` continuam necessárias para a validação de integridade e assinatura do catálogo Premium e para a licença offline assinada; sua permanência não restaura o licenciamento legado.
