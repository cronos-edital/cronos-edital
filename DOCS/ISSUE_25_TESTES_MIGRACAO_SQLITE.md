# Issue #25 — Testes completos de migração do SQLite

## Objetivo

Garantir, por testes executáveis no CI, que bancos SQLite criados em versões
históricas conseguem chegar à versão atual sem perda de dados, índices ou
consistência estrutural.

A implementação atual abre o banco na versão **7** e aplica upgrades
sequenciais em `lib/db/database_helper.dart`:

- versão 2: adiciona `concursoNome` e `materiaNome` em `sessoes`;
- versão 3: cria `domain_records`;
- versão 4: cria `app_settings`;
- versão 5: cria índices de `sessoes`;
- versão 6: adiciona `logoBase64` e `logoEmoji` em `concursos`;
- versão 7: adiciona `updatedAt` em `concursos`, `materias` e `sessoes`.

## Plano de cobertura

- [ ] Criar fixtures mínimas para as versões históricas relevantes, com dados
      representativos em cada tabela existente na versão.
- [ ] Abrir cada fixture com a versão atual e executar o upgrade sequencial.
- [ ] Comparar os dados preservados antes e depois da migração.
- [ ] Verificar tabelas, colunas, índices e versão final do banco.
- [ ] Cobrir uma falha durante o upgrade e verificar o comportamento de uma
      nova tentativa, sem marcar a migração como concluída parcialmente.
- [ ] Garantir que os testes sejam compatíveis com o ambiente executado no CI.
- [ ] Documentar a atualização obrigatória das fixtures quando a versão do
      banco for incrementada.

## Critérios de aceite

A issue estará concluída quando todos os itens acima estiverem cobertos por
testes automatizados e a suíte correspondente estiver sendo executada pelo
workflow de CI, sem depender de um banco persistente da máquina local.

## Manutenção futura

Ao alterar `version` em `DatabaseHelper._initDB`, a alteração deve incluir:

1. a nova etapa em `_upgradeDB`;
2. a fixture da versão anterior;
3. os testes de upgrade, preservação de dados e estrutura;
4. a atualização desta documentação.

Referência: [Issue #25](https://github.com/henriquecof/app_concursos/issues/25).
