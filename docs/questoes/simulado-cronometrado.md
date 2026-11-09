# Simulado cronometrado (#36)

Decisões do agente (2026-11-09), com delegação do responsável. O
responsável definiu só a origem das questões: o usuário cadastra à mão ou
importa um arquivo JSON ([formato-importacao.md](formato-importacao.md)).

## Onde fica

**Concurso → Simulados → ícone de cronômetro** (`TelaSimuladoCronometrado`).
É Premium, como o Banco de Questões: sem Premium, a tela mostra o bloqueio e
o botão para conhecer o Premium.

## Montagem

1. O usuário informa o tempo total em minutos, a banca (opcional) e quantas
   questões quer de cada matéria do concurso. Com isso ele imita a prova
   real: mesmo tempo, mesmo número de questões e mesma distribuição.
2. Ao lado de cada matéria aparece quantas questões do banco servem para ela.
   Uma questão serve quando o campo `materia` é igual ao nome da matéria do
   concurso, sem diferenciar caixa, acento ou espaços. Com banca escolhida,
   só entram questões dessa banca.
3. Se alguma matéria pede mais questões do que o banco tem, o botão Iniciar
   fica desativado e a linha mostra quantas existem.
4. As questões são sorteadas dentro de cada matéria e agrupadas na ordem das
   matérias do concurso (`ordem`), como num caderno de prova.

Função pura: `montarSimulado` em `lib/servicos/simulado_cronometrado.dart`,
com teste de regressão em `test/servicos/simulado_cronometrado_test.dart`.

## Prova

- Uma questão por vez, com Anterior/Próxima e contador de respondidas.
- O título mostra o tempo restante. O tempo é calculado pelo relógio, não por
  contagem de ticks, então segundo plano não atrasa o fim.
- Ao esgotar o tempo, o simulado é entregue sozinho.
- Entregar antes pede confirmação e avisa quantas estão sem resposta. Voltar
  durante a prova também abre essa confirmação.
- Sem resposta conta como erro. Gabarito e comentário só aparecem no
  resultado.

## Resultado

- Nota geral e por matéria em percentual de acertos, com uma casa decimal
  (`corrigirSimulado`).
- O resultado é gravado como um `Simulado` comum do concurso
  (`ct_simulados`): `notaGeral`, `notasPorMateria` por id da matéria e
  observação "N de M questões em X de Y min (banca)". Por isso aparece na lista
  de simulados e no dashboard de desempenho sem cálculo duplicado.
- `extras` guarda `origem: "cronometrado"`, `acertos`, `total`,
  `duracaoMinutos`, `tempoUsadoSegundos` e `banca`.
- A tela lista cada questão com a resposta dada, o gabarito e o comentário.

## Fora do escopo

- Não há banco oficial nem curadoria de questões; o simulado usa só o banco do
  usuário.
- Não há pausa: o tempo corre como numa prova real.
- Um simulado interrompido (app encerrado no meio) não é retomado nem gravado.
