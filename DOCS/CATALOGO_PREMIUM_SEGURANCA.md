# Catálogo premium: contrato de segurança

## Escopo

O aplicativo só aceita um catálogo premium assinado e só instala arquivos cuja origem, schema, tamanho e hash estejam de acordo com o catálogo.

## Envelope versionado

```json
{
  "version": 1,
  "payload": {
    "version": 1,
    "editais": [
      {
        "id": "identificador-estavel",
        "titulo": "Nome do edital",
        "arquivo": "https://raw.githubusercontent.com/.../edital.json",
        "sha256": "64 caracteres hexadecimais",
        "tamanhoBytes": 12345
      }
    ]
  },
  "signature": "assinatura Ed25519 em base64url"
}
```

A assinatura é calculada sobre o JSON canônico de `payload`: objetos com chaves em ordem lexicográfica, listas preservadas e valores serializados em UTF-8. O catálogo deve ser assinado fora do aplicativo; a chave privada nunca é distribuída. A chave pública de verificação está em `CatalogoPremiumSecurity`.

## Regras de aceitação

- `version` do envelope e do payload deve ser `1`.
- Cada edital precisa de `id`, `arquivo`, `sha256` e `tamanhoBytes` válidos.
- URLs absolutas precisam usar HTTPS e o host `raw.githubusercontent.com`; URLs relativas são resolvidas contra a URL oficial do catálogo.
- O catálogo tem limite de 2 MiB e 500 editais.
- O arquivo tem limite de 100 MiB, precisa ter exatamente o tamanho declarado e seu SHA-256 precisa coincidir antes do cache e da importação.
- Catálogo inválido não substitui o cache válido. Arquivo inválido não é armazenado nem importado.
- O cache é usado somente depois da mesma validação criptográfica e estrutural; isso impede que uma adulteração local vire uma fonte confiável.

## Rollback e publicação

A importação do concurso usa a transação existente do `DatabaseHelper`. Falhas de schema, assinatura ou integridade ocorrem antes da importação. Para publicar uma atualização, gere os arquivos, calcule `sha256` e `tamanhoBytes`, monte o payload canônico, assine-o com a chave privada mantida no CI/cofre e publique o envelope. Nunca altere arquivos já publicados sem alterar o hash e gerar uma nova assinatura.

## Situação encontrada na análise

Na análise da branch `28-p1-assinar-catálogo-premium-e-validar-hash-origem-e-schema-dos-arquivos`, a URL atualmente configurada ainda retornava um catálogo legado sem `version`, `payload`, `signature`, `sha256` e `tamanhoBytes` (92 editais). Com a correção, esse conteúdo é rejeitado deliberadamente, em vez de ser tratado como fonte confiável. A publicação do novo envelope e a troca da chave pública provisória pela chave oficial precisam ser feitas no repositório publicador antes de disponibilizar a biblioteca premium em produção.

## Checklist da issue #28

- [x] Envelope assinado com Ed25519 e schema versionado.
- [x] Verificação da assinatura antes de aceitar o catálogo.
- [x] Allowlist de origem e HTTPS.
- [x] Limites de tamanho e quantidade.
- [x] SHA-256 e tamanho validados antes do cache/importação.
- [x] Cache legado não assinado rejeitado.
- [x] Falhas de validação bloqueiam a instalação.
- [ ] Substituir a chave pública provisória pela chave oficial do ambiente de produção.
- [ ] Automatizar a geração/assinatura do catálogo no repositório publicador.
