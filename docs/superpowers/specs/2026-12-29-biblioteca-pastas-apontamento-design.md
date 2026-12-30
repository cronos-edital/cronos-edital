# Biblioteca: pastas do app e apontamento para o arquivo original

Data: 2026-12-29 · Alvo: versão 1.11.0 · Plataformas: Android (apontamento); pastas e subpastas em todas.

## Objetivo

1. O usuário cria **pastas e subpastas dentro do app** para organizar os conteúdos da Biblioteca.
2. No **Android**, ao importar um arquivo, o app **não copia** o arquivo: guarda no banco local só o **apontamento** para o lugar onde ele já está. Isso evita duplicados no armazenamento.
3. Ao importar, o app detecta se o arquivo **já está na Biblioteca** e reaproveita o item em vez de criar outro.

Linux, Windows e web ficam como estão (o caminho já é o do arquivo original; duplicidade não é preocupação).

## Entendimento confirmado com o usuário

- "Pasta" é uma pasta **organizadora no banco** (ex.: "Direito", "Resumos"), não uma pasta física no celular.
- "Não duplicar" significa não criar nenhuma cópia do arquivo em outro local.
- Aceita-se que, se o original for movido ou apagado, o item deixe de abrir ("arquivo não encontrado").

## Situação atual (verificada no código)

- A importação usa `file_selector` (`openFile`). No Android ele **copia o arquivo para o cache do app** (`{cacheDir}/{uuid}/{nome}`) e devolve esse caminho; a Biblioteca guarda esse caminho em `caminhoLocal`. A cópia é a causa do duplicado e pode ser apagada pelo sistema.
- O recurso é um registro genérico da coleção `ct_recursos` (`RecursosService`); abrir usa `OpenFile.open(File.path)` via `SyncService.arquivoParaAbrir`.
- A sincronização de arquivos (`SincronizadorArquivos`, `BibliotecaArquivos`) lê o arquivo com `File`, calcula SHA-256, envia à nuvem por hash e guarda cópias baixadas em `biblioteca/` (cache de sincronização). Limite 50 MB; tipos `pdf`, `epub`, `nota`.
- O projeto já tem código nativo Android (`MainActivity.kt` com `MethodChannel`s), então um canal novo segue o padrão existente.
- Não há permissão de armazenamento no manifesto; o plano **não** adiciona nenhuma.

## Desenho

### 1. Apontamento no Android (Storage Access Framework)

Canal nativo novo `cronos/documentos` (Kotlin, `DocumentosBridge`):

| Método | O que faz |
|---|---|
| `escolher(mimes, multiplo)` | `ACTION_OPEN_DOCUMENT`; para cada arquivo chama `takePersistableUriPermission(READ)`; devolve `uri`, `nome`, `tamanho`, `mime`. |
| `metadados(uri)` | Existe? tamanho, nome (via `ContentResolver`). |
| `abrir(uri, mime)` | `ACTION_VIEW` com `FLAG_GRANT_READ_URI_PERMISSION`. |
| `sha256(uri)` | SHA-256 em streaming, sem carregar o arquivo inteiro. |
| `ler(uri)` | Bytes (só para envio de sincronização, respeitando o limite de 50 MB). |
| `liberar(uri)` | `releasePersistableUriPermission` ao excluir o item. |

No Dart, interface `FonteDocumentos` com implementação Android (canal) e falsa para testes. O seletor atual (`file_selector`) continua em Linux, Windows e web.

O recurso passa a guardar em `caminhoLocal` o `content://…`. Campos novos opcionais no recurso: `uriPersistente: true` (distingue de caminho de arquivo; também detectável pelo prefixo `content://`).

Limite do Android: o sistema guarda um número limitado de permissões persistentes (128 até o Android 10, 512 do 11 em diante). Ao se aproximar do limite, o app avisa; ao exceder, a importação mostra um erro claro e não cria o item.

### 2. Detecção de duplicidade (só Android)

Ao importar, para cada arquivo escolhido:

1. **Mesmo `uri` já existe em `ct_recursos`** → duplicidade certa. Não cria item. Mostra "Este arquivo já está na Biblioteca" e oferece **abrir o existente** ou **vincular o existente à matéria/tópico/pasta escolhidos** (sem criar nada).
2. **`uri` diferente, mesmo nome e mesmo tamanho** → duplicidade provável (o mesmo arquivo apontado por outro provedor). Pergunta: "Parece o mesmo arquivo. Usar o existente ou adicionar mesmo assim?"
3. Caso contrário, cria o item.

A comparação é por URI e por nome+tamanho, sem ler o conteúdo. O hash só é calculado quando a sincronização precisa dele.

### 3. Pastas e subpastas do app

- Nova coleção `ct_pastas_biblioteca` (registro genérico, sincroniza como as demais): `id` (`pasta_<µs>`), `nome`, `paiId` (opcional; vazio = pasta na raiz), `criado`, `modificado`.
- Recurso ganha o campo opcional `pastaId`. Sem `pastaId` = raiz ("Sem pasta").
- **Profundidade máxima de 5 níveis**, para a navegação continuar legível. Criar ou mover além disso é recusado com mensagem.
- **Nome único por nível:** duas pastas irmãs não podem ter o mesmo nome (sem diferenciar maiúsculas e acentos).
- **Mover pasta:** não pode ir para dentro dela mesma nem de uma descendente (evita ciclo). A tela de destino nem lista essas opções.
- **Excluir pasta não apaga conteúdo:** os itens e as subpastas dela sobem para a pasta pai (ou para a raiz, se ela estava na raiz). A confirmação diz quantos itens e subpastas serão movidos.
- **Sincronização e ciclos:** dois aparelhos podem, offline, mover pastas de forma que juntas formem um ciclo. Ao ler, uma pasta cujo caminho até a raiz forma ciclo, ou que aponta para um `paiId` inexistente (pai excluído em outro aparelho), é tratada como **pasta da raiz**. Nada é apagado e o usuário pode movê-la depois. O mesmo vale para `pastaId` que aponta para pasta inexistente: o item aparece na raiz.
- Pasta funciona com todos os tipos de recurso (arquivo, link, nota, vídeo).
- **UI da Biblioteca (celular e computador):** navegação por pastas, como num gerenciador de arquivos:
  - A lista mostra primeiro as subpastas da pasta atual, depois os itens dela.
  - Um caminho no topo ("Biblioteca › Direito › Constitucional") permite voltar a qualquer nível; o botão voltar do sistema sobe um nível.
  - Ações: "+ Nova pasta" (dentro da atual), renomear, mover e excluir pasta; "Mover para pasta" no item, com seletor em árvore.
  - **Busca e filtros por tipo** continuam valendo em toda a Biblioteca, ignorando a pasta atual e mostrando em que pasta cada resultado está.
  - Cada pasta mostra a contagem de itens (inclui subpastas).

### 4. Abrir, arquivo ausente e reapontar

- Abrir um recurso com `content://` usa `abrir(uri, mime)`. Se `metadados` indicar que não existe ou sem permissão: mensagem "Arquivo não encontrado ou sem permissão" e ação **Reapontar arquivo** (escolhe de novo e troca só o `uri`, mantendo vínculos, pasta e histórico).
- Excluir o item chama `liberar(uri)`; não apaga o arquivo original.

### 5. Sincronização de arquivos

`SincronizadorArquivos` e `BibliotecaArquivos` deixam de assumir `File` para itens `content://`: lêem tamanho/hash/bytes pela `FonteDocumentos`. O resto (hash na nuvem, limite de 50 MB, download sob demanda) não muda.

Ponto a aceitar: em **outro aparelho** o arquivo baixado da nuvem continua indo para o cache de sincronização (`biblioteca/`), porque lá não existe o original. Esse cache é a função da sincronização, não uma cópia gerenciada pelo usuário.

### 6. Itens já importados

Não há migração automática: os itens atuais apontam para cópias do cache e continuam funcionando enquanto o arquivo existir. Reapontar (item 4) permite corrigir um a um. Fora de escopo: converter em massa.

## Fora de escopo

Pasta física no armazenamento; arrastar e soltar para mover; migração em massa; permissão de "todos os arquivos"; mudança no Linux, Windows e web.

## Testes

- Dart (CI): `FonteDocumentos` falsa; duplicidade por URI e por nome+tamanho; pastas e subpastas (criar, renomear, mover, excluir subindo o conteúdo para o pai, limite de 5 níveis, nome único por nível, recusa de ciclo ao mover, ciclo e pai inexistente vindos da sincronização tratados como raiz, contagem com subpastas); migração de esquema/validação de `ct_pastas_biblioteca` no protocolo de sincronização; sincronizador com fonte falsa; reapontar mantém vínculos.
- Widget: navegação por pastas com caminho no topo, seletor de destino em árvore e diálogo de duplicidade.
- Emulador Android (manual, antes da release): importar PDF de `Downloads`, abrir, importar de novo (deve acusar duplicidade), mover/apagar o original (deve mostrar "não encontrado" e reapontar), reiniciar o app (permissão persiste).
- O Kotlin não roda no CI; a verificação dele é a rodada no emulador.

## Entrega

Versão 1.11.0 (recurso novo). Fluxo padrão: branch, TDD, PR com CI verde, merge, release com APK e **atualização da seção Novidades do site**.

## Riscos

- Código nativo novo sem teste automatizado: mitigado pela rodada no emulador e por manter o canal pequeno.
- Provedores de documentos diferentes (Drive, Downloads, cartão SD) podem responder de forma diferente a `metadados`/`abrir`: a rodada no emulador cobre só o provedor local; os demais ficam sem teste.
- Árvore de pastas editada em dois aparelhos ao mesmo tempo pode gerar ciclos ou pais inexistentes: tratados como raiz na leitura, sem apagar nada.
- Se o usuário mover ou apagar o original, o item deixa de abrir: aceito, com reapontar como saída.
