# Desenho de sincronização segura

Status: desenho aprovado para implementação futura. Nenhum transporte ou fluxo de sincronização é ativado por este documento.

## Objetivo

Preparar a integração futura com um backend para sincronizar dados entre PC e celular somente depois de pareamento explícito, autenticação mútua e validação contra replay.

## Decisões de segurança

- O backend será o ponto de encontro entre os dispositivos; não haverá descoberta LAN automática.
- O pareamento começa com código ou QR Code de uso único, com expiração curta e confirmação explícita no PC e no celular.
- Cada dispositivo terá uma identidade criptográfica própria. A chave privada permanece no dispositivo; o backend armazena apenas a identidade pública e metadados mínimos.
- O transporte de produção será HTTPS/TLS com validação normal de certificado. Payloads também serão autenticados no nível da aplicação para permitir autenticação mútua e auditoria.
- Cada envelope terá protocolVersion, deviceId, keyId, requestId, nonce, issuedAt, expiresAt e signature.
- O backend rejeitará requestId/nonce repetidos, envelopes expirados, relógio fora da janela permitida e assinaturas inválidas.
- A revogação será por dispositivo e keyId; um dispositivo revogado não poderá iniciar novos lotes nem confirmar lotes pendentes.
- O sincronizador local permanecerá desabilitado até a implementação do backend e dos testes de integração.

## Fluxo de pareamento

1. O usuário inicia o pareamento no dispositivo confiável.
2. O backend emite um desafio de uso único com expiração curta.
3. O segundo dispositivo exibe o código/QR e o usuário confirma a mesma identificação nos dois dispositivos.
4. Os dispositivos registram suas chaves públicas no backend por meio do desafio.
5. O backend retorna um vínculo pendente; a ativação só ocorre após as duas confirmações.
6. O app salva somente o identificador do vínculo e referências às chaves protegidas pelo armazenamento seguro da plataforma.
7. Expiração, tentativa inválida ou cancelamento invalidam o desafio e exigem novo pareamento.

## Envelope futuro

```json
{
  "protocolVersion": 1,
  "deviceId": "device-123",
  "keyId": "key-456",
  "requestId": "request-789",
  "nonce": "base64url...",
  "issuedAt": "2026-09-11T12:00:00Z",
  "expiresAt": "2026-09-11T12:05:00Z",
  "operation": "sync.push",
  "payloadHash": "sha256...",
  "signature": "base64url..."
}
```

O payload de dados será validado pelo contrato de DOCS/SYNC_PROTOCOL_V1.md antes de qualquer persistência. A ausência de registros continuará não significando deleção.

## Threat model

| Ameaça | Mitigação planejada |
| --- | --- |
| Interceptor de rede | HTTPS/TLS e assinatura do envelope |
| Dispositivo não autorizado | Pareamento bilateral e autenticação por chave |
| Replay de requisição | nonce/requestId único, timestamp, expiração e janela rejeitada |
| QR/código capturado | uso único, expiração curta e confirmação nos dois dispositivos |
| Chave comprometida | keyId, revogação remota e rotação |
| Backend adulterando payload | hash do payload, assinatura e validação de schema no cliente |
| Perda parcial | lote transacional, IDs aceitos/rejeitados individualmente e retry idempotente |
| Vazamento local | armazenamento seguro da chave privada e nenhum segredo em logs |

## Fora do escopo deste desenho

- endpoint real do backend;
- geração ou persistência de chaves;
- implementação de QR Code;
- chamadas HTTP;
- ativação de sincronização na UI;
- migração de dados para o backend.

Esses itens serão implementados separadamente e só poderão habilitar o fluxo após os testes de segurança e integração passarem.
