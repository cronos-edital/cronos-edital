# Redesenho do Cronos Edital: visual Realeza e fluidez

Data: 26/11/2026. Situação: aguardando aprovação.

## Intenção

As telas são percebidas como rígidas: não há animação ao trocar de página e o conjunto lembra uma
planilha antiga. O app deve parecer profissional, com cores marcantes e movimento fluido.

Referência aprovada: proposta **C · Realeza** com a **transição 1** (deslizar com profundidade).
Arquivo: `~/GIT/cronos-design/cronos-propostas.figcraft`.

## Objetivos

- Trocas de tela animadas em todo o app.
- Mesma linguagem visual (cores, cartões, tipografia, botões) em todas as telas.
- Animações que explicam o que mudou: entrada de conteúdo, progresso e respostas ao toque.
- Versões claras e escuras.

## Fora de escopo

- Nenhuma mudança no banco de dados, nas preferências, na licença ou no catálogo.
- Nenhuma função nova de estudo.
- Painel administrativo, admin mobile e identidade (nome e ícone).

## O que seria um fracasso

- Perder dados ou quebrar a atualização sobre versões antigas.
- Esconder uma função que hoje está acessível.
- Animação que atrasa o uso ou engasga no aparelho.
- Texto ilegível no tema escuro ou com fonte ampliada.

## Restrições

- Flutter, sem dependências novas: as animações usam os recursos do próprio Flutter.
- "Remover animações" do Android desliga todos os movimentos (`MediaQuery.disableAnimations`).
- 18 telas e cerca de 500 cores fixas no código, que passam a vir do tema.
- Os testes existentes continuam passando; um teste só muda quando a interface que ele descreve
  mudar de propósito.
- Aparelho de referência: Poco F5 (Android 15, 1080×2400).

## Abordagens

| Abordagem | Ganho | Custo |
|---|---|---|
| 1. Base primeiro, telas em etapas | Aprovação cedo no aparelho, risco baixo | Telas antigas e novas convivem durante a migração |
| 2. Só tema e transição | Resultado rápido no app inteiro | Layouts antigos permanecem |
| 3. Redesenho completo com animações | Resultado final consistente e profissional | Demora e risco se feito de uma vez |

**Escolha:** as três, com destaque para as animações na terceira. Elas são executadas como etapas
acumulativas, na ordem 2, 1 e 3, para que cada uma entregue uma versão instalável e nada seja
feito duas vezes.

## Etapas

Cada etapa termina com testes verdes, uma release e a sua aprovação no aparelho.

### Etapa A (opção 2): tema e transição

- Paleta Realeza em `lib/app_theme.dart`, clara e escura.
- Transição "deslizar com profundidade" definida no tema, valendo para todas as rotas: a tela nova
  entra pela direita e a anterior recua cerca de 28% e perde opacidade, em cerca de 420 ms.
- Sai junto com a correção de atualização do banco (`v1.0.46`).

### Etapa B (opção 1): base e telas principais

- Valores de cor, espaçamento, raio e sombra num único lugar.
- Componentes reutilizáveis: cabeçalho em degradê, cartão, cartão de destaque, botão, item de
  matéria com progresso, estado vazio e esqueleto de carregamento.
- Tela inicial conforme a proposta: saudação, selo do plano, meta do dia, atalhos e ciclo de hoje.
  As informações atuais (sequência, sugestão, destaques, ranking, estatísticas, produtividade,
  concursos) continuam, abaixo do ciclo.
- Barra de navegação inferior.
- Em seguida, edital, matéria, matérias agrupadas e cadastro de edital.

### Etapa C (opção 3): redesenho completo e animações

- Estudo: cronômetro, flashcards, revisões, simulados, histórico e cronograma.
- Conteúdo e conta: Premium, biblioteca, notificações, paywall e licença.
- Animações:

| Momento | Movimento |
|---|---|
| Abrir uma tela | Cartões surgem em sequência, subindo levemente |
| Metas e barras | Preenchem de zero até o valor; números contam junto |
| Tocar em cartão ou botão | Encolhe levemente e volta |
| Trocar de aba | Esmaece e desliza; o marcador acompanha |
| Carregar | Esqueleto pulsante no lugar do indicador circular, onde há lista ou cartões |
| Virar flashcard | Rotação em 3D |
| Concluir meta ou sequência | Destaque breve de comemoração |
| Listas | Itens entram e saem com animação |

- Ao final, nenhuma cor fixa fora do tema, salvo cores que são dado do usuário.

## Decisões minhas, para você conferir

- **Navegação inferior:** Início, Editais (Premium), Biblioteca e **Mais** (matérias,
  notificações, tema e licença). A proposta mostrava "Perfil", mas o app não tem perfil.
- **Atalhos:** Questões abre "todos os simulados". Simulados, Cartões e Revisões dependem de um
  concurso: com um só, abrem direto; com vários, o app pergunta qual.
- **Meta do dia:** minutos estudados hoje contra a duração do ciclo já configurada.
- **Fonte:** Inter, como nas propostas, incluída no app. Se eu não conseguir obter o arquivo com a
  licença, fica a fonte padrão do Android.
- **Botão flutuante "Estudar":** vira o botão "Estudar agora" do cartão de meta e continua
  alcançável quando o cartão sai da tela.

## Critérios de aceite

- `flutter analyze` sem erros ou avisos e `flutter test` verde em cada etapa.
- Testes de widget para a transição, para a opção de reduzir animações e para os destinos da nova
  navegação.
- Capturas no aparelho, claro e escuro, antes e depois.
- Atualização por cima da versão anterior com os dados preservados.
