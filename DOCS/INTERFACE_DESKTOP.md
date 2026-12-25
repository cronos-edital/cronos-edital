# Interface de computador

Celular e computador têm interfaces próprias sobre os mesmos dados. Linux,
Windows e macOS usam a de computador (`lib/desktop/layout_desktop.dart`);
Android, iOS e web seguem com a de toque.

## Abordagens consideradas

1. Menu lateral com as telas de celular dentro: rápido, mas continua parecendo
   celular. Descartada.
2. Telas desenhadas para computador, entregues em etapas. **Escolhida.**

## Etapa 1 (feita)

- Menu lateral fixo, com a sessão de foco em andamento (`casca_desktop.dart`).
- Início: tabela de concursos e painel de acompanhamento
  (`lib/telas/tela_inicial_desktop.dart`).
- Edital: matérias à esquerda e a matéria escolhida à direita.
- Atalhos: `Ctrl+1` a `Ctrl+7` (seções), `Ctrl+E` (estudar), `Esc` (voltar).

## Etapa 2 (feita)

Cada tela tem a versão de computador em um arquivo `*_desktop.dart` (ou um
desvio curto na própria tela), sobre o mesmo estado e as mesmas ações. Peças
comuns em `lib/desktop/componentes_desktop.dart`.

| Tela | No computador | Teclado |
|---|---|---|
| Agenda | semana em sete colunas; mês em grade com o dia ao lado | |
| Matérias | concursos à esquerda, matérias em grade | |
| Questões | filtros e cadernos fixos; formulário em janela | |
| Biblioteca | tipos à esquerda, recursos em grade | |
| Flashcards | números à esquerda, baralhos ao lado; cards em grade | |
| Estudo de cards | coluna de leitura | Espaço vira, 1–4 avalia |
| Simulados | tabela e painel de detalhes; progresso em duas colunas | |
| Prova cronometrada | mapa de questões ao lado | A–E marca, ← → navega |
| Cronômetro | ajustes à esquerda, relógio ao lado | Espaço inicia ou pausa |

## Etapa 3 (feita)

| Tela | No computador |
|---|---|
| Cronograma | a semana inteira em sete colunas; horas em janela |
| Revisões | atrasadas, hoje e futuras lado a lado; ações em janela |
| Histórico | calendário à esquerda, dia clicado no painel ao lado |
| Caderno de erros | filtros fixos à esquerda; revisão em coluna de leitura |
| Desempenho por banca | pontos fracos e placar em duas colunas |
| Eventos | tabela de prazos |
| Metas | cartões em grade |
| Cadastro de edital | formulário inteiro numa página, sem passo a passo |
| Notificações | ajustes à esquerda, próximos lembretes ao lado |
| Sobre | coluna de leitura |
