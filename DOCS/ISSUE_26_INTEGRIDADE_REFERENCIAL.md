# Issue #26 — Integridade referencial e diagnóstico de órfãos

## Estratégia

A partir da versão 8 do banco, `DatabaseHelper` executa `PRAGMA foreign_keys = ON`
na abertura da conexão. As relações persistidas no SQLite são:

- `materias.concursoId` → `concursos.id`, obrigatório, com `ON DELETE CASCADE`;
- `sessoes.concursoId` → `concursos.id`, opcional para permitir sessões gerais,
  com `ON DELETE CASCADE`;
- `sessoes.materiaId` → `materias.id`, opcional, com `ON DELETE CASCADE`.

Tópicos, subtópicos e demais coleções continuam em `domain_records`, cujo
payload é JSON e não possui colunas relacionais que possam receber foreign key.
Essas relações são cobertas pela validação/diagnóstico da camada de domínio
quando aplicável.

## Compatibilidade e migração

A migração para a versão 8 é preventiva: primeiro identifica e remove, dentro da
migração, sessões e matérias que apontam para pais inexistentes; depois recria as
tabelas principais com as constraints, preservando os registros válidos. Assim,
bancos antigos não falham ao abrir por já conterem dados órfãos e não passam a
persistir novas referências inválidas silenciosamente.

## Diagnóstico e reparo

A API pública está em `DatabaseHelper.instance`:

- `diagnosticarRegistrosOrfaos()` retorna contagens por relação:
  `materias_sem_concurso`, `sessoes_sem_concurso` e `sessoes_sem_materia`;
- `repararRegistrosOrfaos()` remove somente os filhos com referência inválida,
  em uma transação, e retorna as contagens encontradas antes do reparo.

Valores nulos de `sessoes.concursoId` e `sessoes.materiaId` são aceitos por
compatibilidade com sessões gerais; valores preenchidos devem apontar para um
registro existente.

## Cobertura

`test/integridade_referencial_test.dart` verifica:

- ativação do pragma e rejeição de matéria sem concurso;
- detecção e reparo transacional de matéria órfã;
- deleção em cascata de matérias e sessões ao remover um concurso.
