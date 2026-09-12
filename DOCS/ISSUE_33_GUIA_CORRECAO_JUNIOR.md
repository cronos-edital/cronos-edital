# Issue #33 — Guia de correção para desenvolvedor Júnior

> Issue: **[P1] Tratar JSON corrompido e tornar deduplicação recuperável**  
> Objetivo deste documento: explicar **como pensar, implementar, testar e comparar** uma correção para a issue #33 sem depender apenas de copiar a solução final.

## 1. O que você precisa entender antes de alterar código

O Cronos Edital possui dados que historicamente passaram por `SharedPreferences`, cache JSON e SQLite. Em alguns pontos do código, uma coleção é recuperada como `String` e depois convertida com `jsonDecode`.

Existem dois riscos diferentes na issue #33:

1. **JSON corrompido ser interpretado como lista vazia**;
2. **deduplicação considerar duas entidades legítimas como se fossem a mesma coisa**.

Os dois problemas têm a mesma consequência possível: **perda de dados sem possibilidade simples de recuperação**.

---

## 2. Problema A — JSON inválido virando lista vazia

Um padrão perigoso é semelhante a este:

```dart
try {
  final dados = jsonDecode(json);
  return dados is List ? dados : [];
} catch (e) {
  return [];
}
```

O código parece seguro porque o app não trava. Porém, existe um problema grave:

- havia um valor salvo;
- esse valor não pôde ser interpretado;
- o sistema passa a agir como se **não existisse nenhum dado**.

Se depois desse `return []` ocorrer uma gravação, o valor corrompido pode ser substituído por uma lista vazia válida:

```json
[]
```

Nesse momento perdemos a possibilidade de investigar ou recuperar o conteúdo anterior.

### Regra que deve ser aplicada

**Erro de parsing não significa coleção vazia.**

São três estados diferentes:

```text
sem valor salvo     -> coleção vazia pode ser válida
JSON válido []      -> coleção vazia é realmente o dado salvo
JSON inválido       -> dado corrompido; não podemos assumir que está vazio
```

A implementação deve preservar essa diferença.

---

## 3. Problema B — deduplicação pelo nome

Antes da correção, tópicos e subtópicos podiam usar uma assinatura baseada em algo semelhante a:

```text
materiaId + nome normalizado
```

Imagine estes registros:

```json
[
  {
    "id": "topico-001",
    "materiaId": "direito",
    "nome": "Princípios"
  },
  {
    "id": "topico-002",
    "materiaId": "direito",
    "nome": "Princípios"
  }
]
```

Os nomes são iguais, mas os IDs são diferentes.

Logo, para o sistema são **duas entidades diferentes**.

Se deduplicarmos apenas por nome, um dos registros será descartado.

### Regra que deve ser aplicada

A prioridade deve ser:

```text
1. Existe ID estável?             -> usar o ID
2. Não existe ID?                 -> avaliar fallback explícito
3. Não há identidade confiável?   -> preservar o registro
```

O nome **não deve substituir um ID existente**.

---

# 4. Estratégia recomendada de correção

A correção pode ser dividida em quatro pequenas responsabilidades.

## 4.1. Criar uma camada de backup/recovery

Antes de corrigir os lugares que leem JSON, precisamos ter onde guardar o valor problemático.

Crie um serviço responsável por armazenar:

- chave/coleção de origem;
- data do problema;
- motivo do backup;
- mensagem do erro;
- conteúdo bruto original;
- IDs que seriam removidos, quando aplicável.

Uma estrutura possível:

```dart
class DataRecoveryBackup {
  final String id;
  final String sourceKey;
  final String reason;
  final String createdAt;
  final String error;
  final List<String> affectedRecordIds;
}
```

Não tente corrigir o JSON dentro desse serviço.

A responsabilidade dele é **preservar exatamente o que existia**.

### Por que salvar o conteúdo bruto?

Considere:

```text
[{"id":"1"}, {quebrado]
```

Não podemos saber automaticamente o que o usuário pretendia salvar.

Se alterarmos o conteúdo durante o backup, podemos destruir justamente a informação necessária para recuperar o arquivo manualmente.

---

## 4.2. Interceptar corrupção na camada de storage

A melhor posição para impedir perda silenciosa é a camada central de persistência.

No projeto, revise principalmente:

```text
lib/db/app_storage.dart
```

Antes de aceitar uma string como coleção:

```dart
final decoded = jsonDecode(raw);
```

verifique também:

```dart
if (decoded is! List) {
  throw FormatException(...);
}
```

No `catch`:

1. salve backup do valor original;
2. registre a chave afetada;
3. registre o erro;
4. **não continue a operação como se fosse `[]`**;
5. propague a exceção ou aborte explicitamente a operação.

Pseudocódigo:

```dart
try {
  final decoded = jsonDecode(raw);

  if (decoded is! List) {
    throw FormatException('Coleção deveria ser uma lista');
  }

  return decoded;
} catch (erro) {
  await criarBackup(raw, erro);
  registrarErro(erro);
  rethrow;
}
```

---

## 4.3. Deduplicar por ID antes de qualquer fallback

Uma maneira simples de implementar é manter um mapa:

```text
assinatura -> posição na lista final
```

Para cada registro:

```dart
if (id existe) {
  assinatura = 'id:$id';
} else {
  assinatura = tentarFallback(...);
}
```

Somente registros **sem ID** podem utilizar fallback por nome.

Para tópicos, por exemplo:

```text
fallback:topico:<materiaId>:<nome-normalizado>
```

Para subtópicos:

```text
fallback:subtopico:<topicoId>:<nome-normalizado>
```

### Caso obrigatório de teste

Entrada:

```json
[
  {"id":"A", "materiaId":"M1", "nome":"Princípios"},
  {"id":"B", "materiaId":"M1", "nome":"Princípios"}
]
```

Saída esperada:

```text
2 registros
```

Nunca apenas um.

---

## 4.4. Fazer backup antes de operações destrutivas

Além da deduplicação automática, existem operações que removem várias entidades relacionadas.

Revise principalmente:

```text
lib/servicos/limpeza_duplicados_service.dart
lib/servicos/concurso_cascade_service.dart
```

A ordem segura é:

```text
1. ler todas as coleções necessárias
2. validar todas as coleções
3. calcular o que será removido
4. criar backup/snapshot
5. somente então começar a gravar
```

Evite este fluxo:

```text
ler coleção A
alterar coleção A
ler coleção B
B está corrompida
```

Nesse cenário a operação terminou pela metade.

Prefira:

```text
ler A
ler B
ler C
validar tudo
backup A/B/C
alterar A
alterar B
alterar C
```

---

# 5. Caso especial — limpeza de concursos duplicados

A limpeza antiga existe para corrigir um bug histórico dos **editais premium**, no qual o mesmo edital podia receber IDs diferentes.

Por isso, existe uma necessidade real de fallback por atributos como:

```text
nome + banca + cargo
```

Mas esse fallback não pode ser aplicado indistintamente.

Dois concursos cadastrados manualmente podem legitimamente possuir:

```text
mesmo nome
mesma banca
mesmo cargo
IDs diferentes
```

A correção deve restringir essa heurística ao contexto em que sabemos que existiu o bug histórico, por exemplo:

```dart
if (concurso['origem'] == 'premium') {
  // fallback legado permitido
}
```

Assim fica explícito no código que estamos executando uma **regra de migração**, e não redefinindo a identidade de todas as entidades do sistema.

---

# 6. A flag de migração só deve ser salva após sucesso

Observe este antipadrão:

```dart
try {
  await executarLimpeza();
} finally {
  await marcarComoExecutada();
}
```

Se a limpeza falhar, o `finally` também é executado.

Resultado:

```text
limpeza falhou
+
flag diz que limpeza terminou
=
problema nunca será tentado novamente
```

O comportamento correto é:

```dart
try {
  final resultado = await executarLimpeza();
  await marcarComoExecutada();
  return resultado;
} catch (e) {
  registrarErro(e);
  // não marca como executada
}
```

---

# 7. Testes que você deve escrever ANTES da correção

Crie testes pequenos. Não tente validar tudo em um único teste.

## Teste 1 — colisão legítima de nomes

```text
Dado:
  dois tópicos
  mesmo nome
  mesma matéria
  IDs diferentes

Esperado:
  ambos permanecem
```

## Teste 2 — ID realmente duplicado

```text
Dado:
  dois registros
  mesmo ID

Esperado:
  permanece uma entidade
  versão mais recente vence
  registro removido é identificado
```

## Teste 3 — fallback sem ID

```text
Dado:
  dois tópicos sem ID
  mesma matéria
  mesmo nome normalizado

Esperado:
  fallback é utilizado explicitamente
```

## Teste 4 — JSON corrompido

Use algo como:

```text
[{"id":"1"}, {quebrado]
```

Esperado:

```text
parsing falha
backup é criado
conteúdo do backup == conteúdo original
chave afetada está registrada
erro está registrado
```

## Teste 5 — limpeza com corrupção

```text
Dado:
  coleção necessária para limpeza está corrompida

Esperado:
  limpeza aborta
  nenhuma coleção é sobrescrita com []
  backup existe
  flag de migração não é marcada como concluída
```

---

# 8. Como executar os testes

Na raiz do projeto:

```bash
flutter test
```

Durante o desenvolvimento, execute apenas os testes relacionados:

```bash
flutter test test/collection_deduplicator_test.dart
flutter test test/data_recovery_service_test.dart
```

Depois execute análise estática:

```bash
flutter analyze
```

Nenhuma correção da issue deve ser considerada concluída se os testes novos passam mas testes antigos quebram.

---

# 9. Exercício recomendado para o desenvolvedor Júnior

Para aproveitar esta issue como exercício, não trabalhe diretamente na branch da solução.

Crie uma branch a partir da `main`:

```bash
git checkout main
git pull
git checkout -b treino/issue-33
```

Implemente a solução seguindo apenas este documento e a descrição da issue.

Quando seus testes estiverem passando, compare com a implementação de referência:

```bash
git diff main..33-p1-tratar-json-corrompido-e-deduplicacao-recuperavel
```

Para comparar somente os arquivos principais:

```bash
git diff \
  treino/issue-33..33-p1-tratar-json-corrompido-e-deduplicacao-recuperavel \
  -- lib/db/app_storage.dart \
     lib/servicos/data_recovery_service.dart \
     lib/utils/collection_deduplicator.dart
```

Não procure apenas diferenças de sintaxe.

Compare estas decisões:

- a sua solução preserva o valor bruto?
- o erro informa qual coleção falhou?
- uma operação destrutiva é interrompida antes da primeira escrita?
- IDs diferentes sobrevivem mesmo com nomes iguais?
- existe backup antes de remover registros?
- o fallback de nome está claramente limitado?
- uma migração com erro pode ser executada novamente?

Se essas propriedades forem equivalentes, a solução pode estar correta mesmo que o código seja diferente.

---

# 10. Erros comuns ao tentar resolver esta issue

## Erro 1 — apenas adicionar `try/catch`

```dart
catch (_) {
  return [];
}
```

Isso é exatamente parte do problema.

## Erro 2 — fazer log mas perder o payload

```dart
catch (e) {
  logErroTratado(...);
  return [];
}
```

O log informa que houve problema, mas não permite recuperar os dados.

## Erro 3 — deduplicar primeiro por nome e depois por ID

A ordem importa.

Se o nome for usado primeiro, dois IDs legítimos podem ser descartados antes de o algoritmo sequer verificar a identidade real.

## Erro 4 — criar backup depois de excluir

Backup deve existir **antes da primeira mutação**.

## Erro 5 — restaurar automaticamente JSON ainda corrompido

Backup de JSON inválido serve inicialmente para:

```text
preservar
exportar
investigar
reparar
```

Só depois de voltar a ser uma estrutura válida ele deve retornar para o armazenamento ativo.

---

# 11. Mapeamento com os critérios de aceite da issue #33

| Critério | Evidência esperada |
|---|---|
| JSON inválido não vira coleção vazia silenciosamente | parsing protegido + erro + backup |
| Conteúdo original permanece recuperável | payload bruto armazenado/exportável |
| Deduplicação prioriza IDs estáveis | testes com nomes iguais e IDs diferentes |
| Itens removidos possuem log/backup | snapshot antes da limpeza + IDs afetados |
| Testes cobrem cache corrompido | teste do serviço de recovery |
| Testes cobrem colisões legítimas | teste do deduplicador |

---

# 12. Resultado que queremos atingir

Ao final, a aplicação deve seguir esta regra:

> **Na dúvida, preservar o dado é mais importante do que “limpar” automaticamente.**

Uma falha explícita e recuperável é melhor que uma operação aparentemente bem-sucedida que apaga informação legítima.

Essa é a principal ideia técnica da issue #33.
