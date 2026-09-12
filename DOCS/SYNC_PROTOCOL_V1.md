# Protocolo de sincronizacao v1

## Objetivo

Definir o contrato formal dos payloads de sincronizacao antes de qualquer persistencia. A sincronizacao funcional permanece desabilitada ate a conclusao dos itens de seguranca relacionados. O desenho de pareamento, autenticacao, replay e revogacao esta em DOCS/SYNC_SECURITY_DESIGN.md.

## Envelope

```json
{
  "protocolVersion": 1,
  "schemaVersion": 1,
  "collections": {
    "ct_concursos": [],
    "ct_materias": []
  }
}
```

## Compatibilidade

- `protocolVersion`: somente `1` e aceito nesta versao.
- `schemaVersion`: somente `1` e aceito nesta versao.
- versoes desconhecidas ou incompativeis rejeitam o payload inteiro.

## Regras gerais

- o payload completo deve ser validado antes de qualquer escrita;
- payload invalido e rejeitado por inteiro;
- colecoes desconhecidas sao rejeitadas;
- campos obrigatorios devem existir e ter o tipo esperado;
- IDs devem ser `String`, nao vazios e unicos dentro da colecao;
- relacoes entre entidades devem referenciar IDs existentes no mesmo payload;
- colecoes inesperadamente vazias sao rejeitadas para impedir exclusao acidental;
- nenhum registro e persistido antes da validacao completa.

- cada registro pode informar `updatedAt` em formato ISO-8601;
- em conflito de ID, vence o registro com `updatedAt` mais recente; payloads legados sem timestamp usam last-write-wins;
- a ausência de um ID no payload incremental nunca significa deleção local;
- a confirmação de sessões deve ser individual; falhas mantêm o registro pendente para retry.


## Limites

| Limite | Valor |
| --- | ---: |
| Payload global | 5 MiB |
| Registros por colecao | 10.000 |
| ID | 128 caracteres |
| Texto curto | 500 caracteres |
| Texto longo | 10.000 caracteres |

## Schemas principais

### `ct_concursos`

Obrigatorios:
- `id`: string, max. 128;
- `nome`: string, max. 500.

Opcionais comuns:
- `updatedAt`: string ISO-8601; usado para resolver conflitos por versão.

Opcionais:
- `banca`: string, max. 500;
- `logoBase64`: string, max. 10.000;
- `logoEmoji`: string, max. 32.

### `ct_materias`

Obrigatorios:
- `id`: string, max. 128;
- `concursoId`: string, max. 128;
- `nome`: string, max. 500.

Relacao:
- `concursoId` deve existir em `ct_concursos`.

### `ct_topicos`

Obrigatorios:
- `id`: string, max. 128;
- `materiaId`: string, max. 128;
- `nome`: string, max. 500.

Relacao:
- `materiaId` deve existir em `ct_materias`.

### `ct_subtopicos`

Obrigatorios:
- `id`: string, max. 128;
- `topicoId`: string, max. 128;
- `nome`: string, max. 500.

Relacao:
- `topicoId` deve existir em `ct_topicos`.

### `ct_sessoes`

Obrigatorios:
- `id`: string, max. 128;
- `concursoId`: string, max. 128;
- `materiaId`: string, max. 128;
- `data`: string, max. 64;
- `duracaoSegundos`: inteiro.

Relacoes:
- `concursoId` -> `ct_concursos`;
- `materiaId` -> `ct_materias`;
- `topicoId`, quando presente, -> `ct_topicos`.

### Demais colecoes

As colecoes `ct_questoes`, `ct_excluidos_concursos`, `ct_simulados`, `ct_recursos`, `ct_flashcard_decks`, `ct_flashcard_log` e `ct_revisoes` exigem ao menos `id` valido nesta versao inicial do protocolo. Seus contratos podem ser endurecidos incrementalmente sem alterar a regra central de validacao integral.

### `ct_flashcards`

Obrigatorios:
- `id`: string, max. 128;
- `deckId`: string, max. 128.

Opcionais:
- `frente`: string, max. 10.000;
- `verso`: string, max. 10.000.

Relacao:
- `deckId` deve existir em `ct_flashcard_decks`.

## Semantica de payload vazio

Um envelope sem colecoes, ou uma colecao vazia onde `allowEmpty = false`, e rejeitado. Assim, um payload vazio inesperado nunca pode ser interpretado como instrucao de substituir/apagar dados persistidos.
