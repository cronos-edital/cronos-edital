# Layout: tokens de cor 60/30/10, navegação e Início (celular)

Status: aprovado em brainstorm (opção C, em fases). Data: 2026-12-27.

## Objetivo
Dar coerência visual ao tema "Realeza" e reorganizar a navegação e o Início
no celular. O desktop mantém o menu lateral e só herda os tokens de cor.

## Regra 60/30/10
- **60% neutro**: fundo, cartões, listas, texto. Claro: `mist` + branco; escuro: `#071030`/`#101B45`.
- **30% marca (azul)**: AppBar, navegação, botões primários, abas, progresso (`deep`, `blue`, `sky` no escuro).
- **10% destaque (dourado `#F5B301`)**: ação principal, indicador da aba ativa, streak/conquistas. Texto sobre dourado usa `deep`; dourado nunca é cor de texto sobre fundo claro.
- **Fora da regra**: cores de estado (`sucesso`, `alerta`, `erro`), só para feedback.
- Implementação: `ThemeExtension` `CronosCores` + `context.cores`.

## Fase 2: navegação e Início (celular)
- `NavigationBar` M3: Início, Estudar (badge com a sessão ativa), Agenda (agenda/cronograma/revisões), Questões (banco/simulados/erros/flashcards), Mais (matérias, biblioteca, histórico, metas, eventos, notificações, configurações, sobre).
- Uma pilha de `Navigator` por aba (`IndexedStack`); voltar do Android sai da aba secundária para o Início antes de fechar o app. O FAB "Estudar" sai.
- Início: (1) cartão "Hoje" (meta em anel, revisões vencidas, matéria sugerida, "Estudar agora"); (2) streak compacto; (3) concursos com anel de progresso e dias até a prova, cartão tracejado para cadastrar; (4) "Desempenho" recolhido e persistido; (5) sem `_atalhosTopo`; AppBar com logo e notificações.
- Esqueletos no lugar de spinners; onboarding de um passo sem concurso.

## Entrega
1. PR 1: `CronosCores`, teste de contraste AA, remoção do verde `#27ae60` (22 usos) e guarda contra regressão.
2. PR 2: migrar as demais cores fixas e zerar exceções.
3. PR 3: casca mobile com barra inferior e pilhas por aba.
4. PR 4: novo Início.
5. PR 5 (opcional): quebrar `tela_flashcards`, `cronometro_screen`, `tela_biblioteca`.

Verificação: `flutter analyze --fatal-warnings --fatal-infos`, `flutter test`, `dart format` nos arquivos alterados; goldens claro/escuro e teste a 200% de fonte nas telas novas.

## Riscos
- Goldens divergem entre CI e host: gerar na imagem do CI.
- Pilha por aba muda o `Navigator.push` de telas que hoje usam a rota raiz: mapear antes do PR 3.
- Contraste do dourado no escuro precisa de teste próprio.

## Fora do escopo
Microanimações, háptico, layout de tablet.
