# Issue #25 — Testes completos de migração do SQLite

## Objetivo

Garantir, por testes executáveis no CI, que bancos SQLite criados em versões históricas chegam à versão atual sem perda de dados, índices ou consistência estrutural.

A implementação atual abre o banco na versão **8** e aplica upgrades sequenciais em `lib/db/database_helper.dart`:

- versão 2: adiciona `concursoNome` e `materiaNome` em `sessoes`;
- versão 3: cria `domain_records`;
- versão 4: cria `app_settings`;
- versão 5: cria índices de `sessoes`;
- versão 6: adiciona `logoBase64` e `logoEmoji` em `concursos`;
- versão 7: adiciona `updatedAt` em `concursos`, `materias` e `sessoes`;
- versão 8: remove registros órfãos e recria as tabelas com integridade referencial.

## Implementação

- Criado `test/database_migration_test.dart` com fixtures mínimas das versões 1 a 7.
- Coberto o upgrade de cada versão histórica até a versão 8.
- Comparados registros de concursos, matérias e sessões antes/depois.
- Verificadas as tabelas `domain_records` e `app_settings`.
- Verificados os índices `idx_sessoes_data` e `idx_sessoes_concurso`.
- Coberto rollback transacional após falha simulada durante a migração; alterações parciais não permanecem no banco.
- Adicionado no `DatabaseHelper` um ponto de teste mínimo que delega à rotina privada existente usando `DatabaseExecutor`.

## Critérios de aceite

- [x] Fixtures das versões históricas cobertas.
- [x] Upgrade sequencial testado até a versão atual (8).
- [x] Dados antes/depois comparados.
- [x] Cenário de falha/interrupção coberto.
- [x] Testes compatíveis com execução no CI via `flutter test`.

## Validação executada

- `dart format lib/db/database_helper.dart test/database_migration_test.dart`
- `flutter test test/database_migration_test.dart` — 8 testes aprovados.
- `flutter analyze` — nenhum problema encontrado.
- `flutter test` — 70 testes aprovados.
- `git diff --check` — aprovado.

## Manutenção futura

Ao alterar a versão do banco em `DatabaseHelper._initDB`, a alteração deve incluir:

1. a nova etapa em `_upgradeDB`;
2. a fixture correspondente no teste de migração;
3. a verificação dos dados e da estrutura final;
4. a atualização desta documentação.

A alteração não muda a versão do banco nem a lógica de produção das migrações. As fixtures usam banco em memória e não dependem de dados locais persistentes.

Referência: [Issue #25](https://github.com/henriquecof/app_concursos/issues/25).
