# Integração com o AnkiDroid

Especificação e decisões da integração direta com o AnkiDroid no mesmo
aparelho Android. Escopo decidido com o mantenedor em 24/12/2026:

- **O AnkiDroid é o dono do agendamento** dos cards que estão nele (opção A).
- **Escolha por baralho** (opção 2): cada baralho do app é estudado "no app"
  (FSRS/SM-2 do Cronos Edital) ou "no AnkiDroid".
- Sincronização com o AnkiWeb está **fora** do escopo.

## Como funciona

O AnkiDroid expõe um `ContentProvider` público (`com.ichi2.anki.flashcards`,
contrato `FlashCardsContract`, AnkiDroid 2.5+; conferido na 2.25.3). O app fala
com ele por um canal nativo próprio (`com.cronosedital.app/ankidroid`,
`AnkiDroidBridge.kt`), sem biblioteca extra. Acesso exige a permissão de
tempo de execução `com.ichi2.anki.permission.READ_WRITE_DATABASE`, pedida
quando o usuário liga a integração. No Android 11+ o manifesto declara o
pacote em `<queries>`.

Disponível só no Android. Na web/desktop o cliente responde "indisponível" e
a interface esconde as opções.

## Modelo de dados (sem migração de esquema)

Baralho (`ct_flashcard_decks`):

- `estudarEm`: `"app"` (padrão, ausente = app) ou `"ankidroid"`.
- `ankidroidDeckId`: id do baralho correspondente no AnkiDroid.

Card (`ct_flashcards`):

- `ankidroid`: `{ "noteId": <long>, "deckId": <long>, "enviadoEm": <iso> }`
  depois de enviado.
- `estudoExterno`: `"ankidroid"` enquanto o baralho do card está no AnkiDroid.
  `isDue` e a projeção da agenda ignoram cards com esse campo; o `srs` do app
  fica intacto.

Fila: card de baralho `ankidroid` sem `ankidroid.noteId` = pendente de envio.

## No AnkiDroid

- Tipo de nota **"Cronos Edital"** criado uma vez: campos `Frente`, `Verso`,
  `Extra`, `CronosId`; um template. Reutilizado se já existir com os mesmos
  campos.
- Baralho: `Cronos Edital::<concurso>::<caminho do baralho>` (subbaralhos do
  app viram subbaralhos `::`).
- Card "virar": Frente/Verso. Card "quiz": alternativas na frente, resposta
  certa no verso, explicação em `Extra`.
- Texto puro é escapado e quebras de linha viram `<br>`; HTML é mantido.
- Tags: `cronos_edital` e `cronos::<origem>` (ex.: `cronos::caderno_erros`).
- Idempotência: antes de criar, procura nota com `CronosId:<id do card>`; se
  existir, só grava o vínculo.

## Fluxos

- **Baralho → AnkiDroid**: pede permissão; cria tipo de nota e baralho;
  envia cards pendentes; marca `estudoExterno` em todos os cards do baralho
  (e subbaralhos). Falha no meio não perde nada: o que não foi enviado
  continua pendente e é reenviado na próxima sincronização.
- **Card novo** (manual, importado ou do caderno de erros) em baralho
  AnkiDroid: gravado no app como pendente e enviado em seguida; se o AnkiDroid
  não estiver disponível, fica na fila.
- **Sincronização**: ao abrir a tela de flashcards e depois de criar cards.
- **Baralho → app**: confirmação avisa que o progresso feito no AnkiDroid não
  volta (o provider não expõe o histórico); remove `estudoExterno`, os cards
  voltam ao agendamento que tinham. Nada é apagado no AnkiDroid; os vínculos
  ficam para não duplicar se o baralho voltar ao AnkiDroid.
- **Revisar pelo app**: tela que pede ao AnkiDroid o próximo card do baralho
  (`schedule`), mostra frente/verso e os 4 botões com os intervalos que o
  AnkiDroid calculou, e devolve a resposta (ease 1–4 + tempo). Botão para
  abrir o AnkiDroid.
- Contagens (aprendendo/revisão/novos) do baralho vêm do AnkiDroid.

## Importar do AnkiDroid (sem arquivo)

Flashcards › Importar › **Importar do AnkiDroid**: lista os baralhos do
AnkiDroid (menos os `Cronos Edital::…`, que já vieram do app), lê o escolhido
com subbaralhos pela API de conteúdo (`readDeck` em `AnkiDroidBridge.kt`) e
passa pelo mesmo conversor da importação de `.apkg`
(`lib/ankidroid/importar_do_ankidroid.dart` → `converterColecaoAnki`).

- Vem: campos renderizados pelos templates do tipo de nota (cloze, reverso),
  tags, subbaralhos e cards suspensos.
- Agendamento: o AnkiDroid não expõe o histórico (revlog). Nas versões que
  expõem as colunas de agendamento (testado no 2.25.3) vêm intervalo, fator,
  revisões, lapsos, estado FSRS e última revisão; a próxima revisão é
  `última revisão + intervalo`. Em versões antigas os cards entram como novos.
- Não vem: imagens e áudio (a pasta de mídia do AnkiDroid não é acessível a
  outros apps). O resumo avisa e sugere exportar `.apkg`.
- Reimportar não duplica (guid da nota + ordem do card).

## Erros tratados

AnkiDroid ausente, permissão negada, provider desativado nas configurações do
AnkiDroid, baralho apagado no AnkiDroid (recriado), nota apagada no
AnkiDroid (card reenviado), coleção do AnkiDroid ocupada (repetir depois).
