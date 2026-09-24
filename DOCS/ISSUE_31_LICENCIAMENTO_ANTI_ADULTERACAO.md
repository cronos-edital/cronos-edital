# Issue #31 — Licenciamento contra adulteração

## Status

Este documento descreve o modelo legado de licenciamento por chave e é mantido apenas como registro histórico da decisão técnica da issue #31.

A partir da issue #82, esse modelo foi descontinuado. O aplicativo não usa mais código de licença, fingerprint de dispositivo, validação Ed25519 de licença, expiração local de licença nem portão de acesso na inicialização.

## Modelo atual

O acesso básico ao Cronos Edital é **Free por padrão**. A ausência de assinatura não bloqueia a abertura do aplicativo.

O estado de acesso é centralizado em `PremiumGate`:

- `false`: usuário Free;
- `true`: usuário com entitlement Premium reconhecido;
- anúncios e limites Free consultam o mesmo estado reativo;
- o valor persistido localmente é cache de estado e não deve ser tratado como prova independente de uma assinatura ativa.

A reconciliação com compras da loja será implementada pela issue #77 usando `in_app_purchase`. A interface de compra será implementada pela issue #78.

## Migração do legado

A migração da #82 remove do aplicativo:

- `LicencaService`;
- `TelaLicenca`;
- geração e validação de fingerprint;
- chave pública e validação Ed25519 usadas exclusivamente para licenças;
- testes da política de validade da licença antiga;
- tratamento especial de `ct_licenca_codigo` no `AppStorage`.

No bootstrap, `LegacyLicenseCleanup` remove somente as chaves antigas de licenciamento:

- `ct_licenca_codigo`;
- `ct_licenca_validada`;
- `ct_licenca_ultimo_relogio`;
- `ct_licenca_identificador_web`.

A limpeza ocorre em `SharedPreferences` e em `app_settings` no SQLite. Coleções de concursos, matérias, sessões, questões e demais dados de domínio não participam dessa limpeza.

## Segurança do Premium

O antigo modelo client-side não deve ser reutilizado para provar entitlement Premium. Compra, restore, cancelamento e expiração devem ser reconciliados com a plataforma de pagamentos conforme #77 e, quando o modelo comercial exigir garantias adicionais, com validação server-side.

As bibliotecas `crypto` e `cryptography` continuam necessárias para a validação de integridade e assinatura do catálogo Premium; sua permanência não representa dependência do licenciamento antigo.
