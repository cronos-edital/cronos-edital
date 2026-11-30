# Importar questões por arquivo JSON

O Banco de Questões (Premium) aceita questões digitadas no app ou importadas
de um arquivo `.json`, em **Banco de Questões → menu → Importar questões
(JSON)**. As questões importadas também alimentam o simulado cronometrado
(ver [simulado-cronometrado.md](simulado-cronometrado.md)).

Decisão do agente (2026-11-09), com delegação do responsável: o formato é
próprio do app, simples o bastante para ser montado à mão, por planilha ou
por um gerador. O app não busca questões de terceiros: o usuário importa o
material que ele tem direito de usar.

Exemplo completo: [exemplo-importacao.json](exemplo-importacao.json).

## Estrutura

Duas formas são aceitas:

```json
{ "formato": "cronos-questoes", "versao": 1, "questoes": [ ... ] }
```

ou só a lista: `[ { ... }, { ... } ]`.

Cada questão:

| Campo          | Obrigatório | Tipo                     | Observação |
|----------------|-------------|--------------------------|------------|
| `enunciado`    | sim         | texto                    | não pode ser vazio |
| `alternativas` | sim         | lista de textos          | de 2 a 10, nenhuma vazia; para Certo/Errado use `["Certo", "Errado"]` |
| `gabarito`     | sim         | número ou letra          | índice começando em 0 (`0` = primeira) ou letra (`"A"` = primeira) |
| `materia`      | não         | texto                    | usado no simulado para casar com a matéria do concurso (ver abaixo) |
| `banca`        | não         | texto                    | filtro |
| `ano`          | não         | texto ou número          | filtro |
| `concurso`     | não         | texto                    | filtro |
| `topico`       | não         | texto                    | filtro |
| `comentario`   | não         | texto                    | mostrado na correção |
| `id`           | não         | texto                    | identificador estável; sem ele o app gera um a partir do conteúdo |

Campos desconhecidos são ignorados.

## Regras

- **Duplicadas:** importar o mesmo arquivo de novo não duplica. Sem `id`, a
  mesma combinação de banca, ano, concurso, matéria, tópico, enunciado e
  alternativas gera o mesmo id. Com `id`, vale o `id`.
- **Inválidas:** uma questão com campo obrigatório ausente, tipo errado ou
  gabarito fora das alternativas é descartada; as demais são importadas. O app
  mostra quantas foram importadas, já existiam e foram descartadas.
- **Limites:** até 5.000 questões e 5 MB por arquivo. Arquivo maior: divida
  em partes.
- **Arquivo rejeitado inteiro:** JSON inválido, objeto sem
  `"formato": "cronos-questoes"` e `"versao": 1`, ou acima dos limites.

## Matéria e simulado

O simulado cronometrado sorteia questões pela matéria do concurso. A questão
entra numa matéria quando `materia` é igual ao nome da matéria cadastrada no
concurso, sem diferenciar maiúsculas, acentos ou espaços nas pontas
(`"lingua portuguesa"` casa com `Língua Portuguesa`).

## Backup

O backup do Banco de Questões (menu → Criar backup) usa outro formato, com
`versaoFormato`, e serve para restaurar o banco em outra instalação. Para
trocar questões entre pessoas ou montar arquivos, use o formato desta página.
