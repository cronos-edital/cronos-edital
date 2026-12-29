# Biblioteca: pastas e apontamento — plano de implementação

> Executado de forma nativa (sem subagentes) a pedido do usuário ("Pode implementar"). Cada tarefa: teste primeiro, depois código, depois commit.

**Goal:** pastas e subpastas na Biblioteca; no Android, importar sem copiar (apontamento `content://`), com detecção de duplicidade.

**Spec:** `docs/superpowers/specs/2026-12-29-biblioteca-pastas-apontamento-design.md`

## Global Constraints

- Profundidade máxima de pastas: 5 níveis. Nome único por nível (sem diferenciar maiúsculas/acentos).
- Excluir pasta sobe subpastas e itens para o pai; nunca apaga conteúdo.
- Ciclo, pai inexistente ou `pastaId` inexistente → tratado como raiz na leitura.
- Android: nenhuma permissão de armazenamento nova; nenhuma cópia do arquivo.
- Linux, Windows e web: comportamento atual inalterado.
- Versão 1.11.0; ao publicar, atualizar a seção Novidades do site.

## Review Focus

- Mover pasta para dentro de si/descendente (recusar). Pasta com pai excluído em outro aparelho (raiz). Dois aparelhos criando ciclo (raiz). Nome repetido com acento/caixa diferente (recusar). Arquivo original apagado (mensagem + reapontar).

## Tarefas

1. `lib/servicos/arvore_pastas.dart` + `pastas_biblioteca_service.dart` (lógica pura e persistência `ct_pastas_biblioteca`; registro da coleção em `app_storage.dart`, `database_helper.dart`, `sync_protocol.dart`, `tela_sincronizacao.dart`). Testes: `test/servicos/arvore_pastas_test.dart`, `pastas_biblioteca_service_test.dart`.
2. `RecursosService.moverParaPasta`, `pastaId` no recurso; excluir pasta sobe itens.
3. `lib/servicos/fonte_documentos.dart` (interface + falsa), `DuplicidadeRecursos`, canal Kotlin `DocumentosBridge`.
4. Importar/abrir/reapontar/excluir com `content://` no Android.
5. Sincronizador de arquivos lendo via `FonteDocumentos`.
6. UI: navegação por pastas (celular e computador), diálogos.
7. Emulador, versão 1.11.0, changelog, PR, release, site.
