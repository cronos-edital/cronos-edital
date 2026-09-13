# Registro de correção P1 — persistência e consistência

Branch: `24-p1-centralizar-persistência-e-garantir-consistência-entre-sqlite-appstorage-e-cache`

## Problemas corrigidos

1. `AppStorage.setString` tratava `ct_concursos`, `ct_materias` e `ct_sessoes` como payload incremental.
   Escritas de snapshot completo não removiam registros ausentes do SQLite.
2. `AppStorage.remove` limpava somente cache para tabelas principais; o SQLite permanecia com registros antigos.
3. Concorrência durante a inicialização podia criar mais de uma instância de `AppStorage` e carregar caches divergentes.
4. Escritas de tabelas principais não usavam a fila serializada de persistência.
5. `TelaCadastroEdital` gravava o mesmo domínio em `AppStorage` e depois diretamente em `DatabaseHelper`, mantendo dois caminhos de escrita.

## Alterações

- Adicionados métodos transacionais de snapshot local em `DatabaseHelper`:
  - `substituirConcursosLocais`;
  - `substituirMateriasLocais`;
  - `substituirSessoesLocais`.
- Cada método substitui a tabela inteira em uma transação SQLite.
- `AppStorage.setString` usa esses métodos para tabelas principais e atualiza cache somente após persistência concluída.
- `AppStorage.remove` usa os mesmos métodos com lista vazia; SQLite e cache são limpos juntos.
- `AppStorage` passou a compartilhar a mesma inicialização assíncrona entre chamadas concorrentes.
- Escritas e remoções de tabelas principais passaram a usar `_writeQueue`.
- Removidas escritas diretas redundantes de concurso e matéria em `TelaCadastroEdital`.
- Preservado o fluxo incremental de sincronização (`sincronizarConcursos`, `sincronizarMaterias`, `substituirSessoes`) para payloads parciais remotos.

## Testes e verificações

- Teste de regressão adicionado em `test/sync_incremental_test.dart`: snapshot local remove registros ausentes.
- `flutter test test/sync_incremental_test.dart test/compatibilidade_rebrand_test.dart test/domain_records_diff_test.dart`: aprovado, 12 testes.
- `dart format` nos arquivos alterados: aprovado.
- `git diff --check`: aprovado.
- `flutter analyze`: sem erros de compilação; permanecem 11 infos preexistentes de lint em outros arquivos.

## Arquivos alterados

- `lib/db/app_storage.dart`
- `lib/db/database_helper.dart`
- `lib/telas/tela_cadastro_edital.dart`
- `test/sync_incremental_test.dart`
- `DOCS/REGISTRO_CORRECAO_P1_PERSISTENCIA.md`

## Commit pendente

Não criar commit nesta etapa. Revisar diff e usar mensagem sugerida:

`fix: centralizar snapshots entre sqlite e app storage`
