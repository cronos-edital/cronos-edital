# Sincronização app ⇄ desktop via Google Drive — desenho

Status: aprovado pelo usuário em 2026-12-28 (conversa). Baseado no estado do `main` v1.8.1+230.

## 1. Objetivo e não-objetivos

Manter celular (Android) e desktop (Linux/Windows/macOS) com os mesmos dados de estudo, usando uma
pasta oculta do Google Drive do próprio usuário. Sem servidor do projeto.

Fora de escopo: sincronização instantânea; tema, notificações, cronômetro em andamento
(`SessaoFoco` ativa) e demais configurações do aparelho; criptografia ponta a ponta (opção futura);
iOS.

## 2. Estado atual relevante

- Dados de domínio em SQLite, tabela `domain_records(collection, recordId, position, payload JSON)`;
  `sessoes`, `concursos`, `materias` têm tabelas próprias (migração em andamento para `domain_records`).
- As escritas são por **substituição da coleção inteira** (`DatabaseHelper.substituirColecaoDominios`).
  Portanto o rastreio de mudanças deve ser feito **nesse ponto único**: comparar payload antigo × novo
  por `id` e carimbar só o que mudou. Não dá para exigir que cada tela carimbe.
- Exclusão só é modelada para concursos (`ct_excluidos_concursos`). Demais coleções apagam a linha.
- `lib/sync/protocol` já define v1 com 16 coleções e `SyncPayloadValidator`. `lib/sync/security`
  descreve pareamento assinado para backend próprio — **não se aplica** (ver §7).

Coleções sincronizadas: `ct_concursos, ct_materias, ct_topicos, ct_subtopicos, ct_sessoes,
ct_questoes, ct_excluidos_concursos, ct_simulados, ct_recursos, ct_flashcard_decks, ct_flashcards,
ct_flashcard_log, ct_revisoes, ct_eventos, ct_caderno_erros, ct_metas`.

## 3. Metadados por registro

Nova tabela `sync_meta(collection, recordId, hlc TEXT, deleted INTEGER, PRIMARY KEY(collection, recordId))`.
Mantida à parte do `payload` para não alterar os modelos nem o protocolo de payload.

- `hlc`: relógio lógico híbrido `<ms-físico>-<contador>-<deviceId>`, comparável como texto.
  Evita que um relógio errado de um aparelho vença sempre; ao receber um HLC maior, o local avança.
- `deleted=1`: lápide. Mantida por 90 dias após todos os dispositivos conhecidos a terem visto
  (ver §5), depois removida.
- Registros existentes na migração recebem HLC do instante da migração, de modo que o primeiro sync
  de dois aparelhos com dados divergentes nunca descarta nada silenciosamente (ver §4, "primeira vez").

## 4. Regras de mesclagem (por coleção)

- **Geral:** vence o maior `hlc` por `(collection, id)`; lápide com maior HLC apaga.
- **Somente-acréscimo** (`ct_sessoes`, `ct_flashcard_log`, `ct_revisoes`): união por `id`; nunca
  sobrescreve; exclusão explícita pelo usuário ainda propaga como lápide.
- **`ct_flashcards`:** o conteúdo (frente/verso/tags) segue a regra geral; o estado de agendamento
  (FSRS) vem do aparelho com a revisão mais recente, não do HLC do registro. Evita perder
  estudo feito offline em um dos lados.
- **Exclusão em cascata de concurso:** gera lápide para o concurso e para cada filho no mesmo lote;
  `ct_excluidos_concursos` continua existindo e também é sincronizada, para que um aparelho atrasado
  não ressuscite o concurso a partir de filhos antigos.
- **Referências órfãs** (filho chega antes do pai ou o pai tem lápide): o filho fica retido em
  quarentena até o lote seguinte; se o pai está apagado, descarta.
- **Primeira vez em um aparelho que já tem dados:** mostra resumo ("X registros só aqui, Y só no outro")
  e mescla por união; nunca apaga em massa. Opções "substituir este aparelho" e "substituir o Drive"
  exigem confirmação explícita.

## 5. Formato no Drive (`appDataFolder`)

```
manifest.json                    { protocolVersion, schemaVersion, createdAt }
dispositivos/<deviceId>.json     { nome, plataforma, ultimoSync, vistoAte: {<deviceId>: seq} }
lotes/<deviceId>/<seq>.json.gz   { protocolVersion, schemaVersion, deviceId, seq, hlcMax, ops: [...] }
snapshots/<deviceId>-<hlc>.json.gz
```

- Cada aparelho escreve **apenas** em `lotes/<seuId>/` e no seu arquivo de dispositivo → sem conflito
  de gravação. `seq` é monotônico por aparelho.
- `op = { c: coleção, id, hlc, del?: bool, payload?: {...} }`.
- Sync = (1) listar `lotes/*` além do `vistoAte` local; (2) baixar, validar, aplicar em uma transação;
  (3) montar e enviar meu lote com tudo cujo HLC > último enviado; (4) atualizar meu arquivo de dispositivo.
- Snapshot: gerado quando a pasta passa de 200 lotes ou 50 MB; aparelho novo parte do snapshot mais
  recente e depois aplica lotes posteriores. Lotes anteriores a um snapshot que todos já viram são removidos.
- Limites: lote ≤ 5 MB descompactado (limite do protocolo); acima disso, divide em vários `seq`.
- Versão: se `protocolVersion`/`schemaVersion` do Drive for maior que a do app, sync pausa com
  mensagem "atualize o app"; nunca aplica parcialmente.

## 6. Quando sincroniza

Ao abrir o app, ao voltar ao primeiro plano, ~10 s após uma alteração (debounce), e botão manual.
Sem push: o outro aparelho só vê a mudança quando abrir/sincronizar. Falha de rede → tenta de novo
no próximo gatilho, com backoff; nenhuma perda porque os lotes são derivados do estado local.

## 7. Autenticação e segurança

- Escopo único `https://www.googleapis.com/auth/drive.appdata`. Não enxerga outros arquivos.
  Não exige verificação do Google; tela de consentimento deve estar "Em produção" (em "Teste", o
  refresh token expira em 7 dias).
- OAuth 2.0 com PKCE. Android: login Google nativo/AppAuth; desktop: navegador do sistema +
  redirecionamento em `http://127.0.0.1:<porta>`. Chamadas REST pelo pacote `http` já usado.
- Refresh token em armazenamento seguro da plataforma (Keystore/Keychain/libsecret/DPAPI), nunca em
  `app_settings` nem em log. IDs de cliente OAuth não são segredo e vão em `--dart-define`/constante.
- Todo payload vindo do Drive passa por `SyncPayloadValidator` antes de tocar o banco; falha em
  qualquer op rejeita o lote inteiro e registra o motivo na tela de status.
- O contrato de pareamento assinado (`lib/sync/security`) é **substituído**: a identidade é a conta
  Google. O arquivo é removido/reescrito na fatia 2 para não deixar contrato morto.
- Criptografia ponta a ponta com senha própria: opção futura (arquivos já são `.gz` com envelope
  versionado, o que permite adicionar cifra sem mudar o modelo).

## 8. Interface

Configurações → "Sincronização": conectar/desconectar conta Google, status (último sync, pendências,
erro), "Sincronizar agora", lista de dispositivos, "Esquecer este aparelho". Desktop usa o mesmo
widget na tela de configurações da casca desktop.

## 9. Fatias de entrega (um PR cada, TDD)

1. **Metadados:** migração `sync_meta`, HLC, carimbo no `substituirColecaoDominios` (diff antigo × novo),
   lápides, cobertura das tabelas com armazenamento próprio. Sem comportamento visível.
2. **Núcleo de sync:** gerador/aplicador de lotes, regras do §4, snapshot, tudo atrás de uma interface
   `SyncTransport` (pasta local como implementação de teste). Testes com 2–3 bancos simulados:
   edição concorrente, exclusão × edição, cascata, órfãos, offline longo, idempotência (aplicar o mesmo
   lote 2×), lote corrompido/adulterado.
3. **Transporte Google Drive:** OAuth PKCE, cliente REST do `appDataFolder`, armazenamento seguro,
   Android e desktop.
4. **Tela e gatilhos:** UI do §8, gatilhos do §6, resumo da primeira sincronização.

## 10. Riscos e perguntas em aberto

- A migração das tabelas próprias (`concursos`, `materias`, `sessoes`) para `domain_records` precisa
  estar concluída ou ser coberta pelo mesmo ponto de carimbo; confirmar na fatia 1.
- Quota/rate limit da Drive API é folgada para esse volume; mesmo assim os lotes são agrupados.
- Relógio do aparelho muito adiantado (dias) avança o HLC dos demais; mitigação: ignorar HLC com mais
  de 24 h no futuro e avisar.
- **Dependência externa do usuário:** projeto no Google Cloud com a Drive API ativada e dois IDs de
  cliente OAuth (Android e Desktop). Passo a passo em `DOCS/SYNC_GOOGLE_CLOUD.md`.
