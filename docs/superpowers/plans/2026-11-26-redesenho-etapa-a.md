# Redesenho, Etapa A: tema Realeza e transição Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Aplicar a paleta Realeza (clara e escura) e a transição "deslizar com profundidade" em todo o app.

**Architecture:** Toda a mudança entra pelo `ThemeData`: cores em `lib/app_theme.dart` e um `PageTransitionsBuilder` próprio, que alcança as rotas `MaterialPageRoute` existentes sem alterar as telas. Layouts e cores fixas ficam para as etapas B e C, que terão planos próprios.

**Tech Stack:** Flutter 3.44.9 (CI), `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-11-26-redesenho-realeza-design.md`

## Global Constraints

- Sem dependências novas.
- Nenhuma mudança no banco de dados, nas preferências, na licença ou no catálogo.
- `MediaQuery.disableAnimations` desliga todos os movimentos.
- Transição: a tela nova entra pela direita; a anterior recua 28% e perde opacidade; 420 ms.
- Texto com contraste mínimo de 4,5:1, nos temas claro e escuro.
- Os nomes públicos de `AppBrand` e `AppTheme.light` / `AppTheme.dark` são mantidos.

## Review Focus

- AppBar sobre azul: telas que fixam cor de texto escura na barra devem continuar legíveis (conferir no aparelho, Task 3).
- Voltar no meio da animação (toque duplo ou gesto) não pode travar nem deixar a tela anterior apagada.
- "Remover animações" ligado: abrir e voltar funcionam sem deslocamento nem esmaecimento.
- Cronômetro flutuante (`SessaoFocoHost`) continua parado sobre as telas durante a transição.
- Gesto de voltar do Android 15 continua funcionando.

---

### Task 1: Paleta Realeza

**Files:**
- Modify: `lib/app_theme.dart`
- Test: `test/ui/tema_realeza_test.dart`

**Interfaces:**
- Produces: `AppBrand.{navy, blue, sky, gold, emerald, slate, mist, deep, muted}` (`Color`); `AppTheme.light`, `AppTheme.dark` (`ThemeData`).

Valores:

| Papel | Claro | Escuro |
|---|---|---|
| Fundo (`scaffoldBackgroundColor`) | `#F3F6FC` | `#071030` |
| Cartão (`cardTheme.color`, `colorScheme.surface`) | `#FFFFFF` | `#101B45` |
| Texto (`colorScheme.onSurface`) | `#0B1533` | `#F3F6FC` |
| Texto secundário (`onSurfaceVariant`) | `#5B6B8C` | `#A9B7DD` |
| Primária / sobre a primária | `#1D4ED8` / `#FFFFFF` | `#5B8CFF` / `#071030` |
| Secundária / sobre a secundária | `#F5B301` / `#0B1F5C` | `#F5B301` / `#0B1F5C` |
| Borda (`outlineVariant`, borda do cartão) | `#E4EAF6` | `#1E2C66` |
| Barra superior (fundo / texto) | `#0B1F5C` / `#FFFFFF` | `#0B1F5C` / `#FFFFFF` |
| Botão flutuante (fundo / texto) | `#F5B301` / `#0B1F5C` | `#F5B301` / `#0B1F5C` |

`AppBrand`: `navy #0B1533`, `blue #1D4ED8`, `sky #5B8CFF`, `gold #F5B301`, `emerald #059669`, `slate #E4EAF6`, `mist #F3F6FC`, `deep #0B1F5C`, `muted #5B6B8C`. Cartões com raio 20; botões elevados e preenchidos com raio 24.

- [ ] **Step 1: Escrever os testes que falham**

```dart
double contraste(Color a, Color b) {
  final l1 = a.computeLuminance(), l2 = b.computeLuminance();
  return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05);
}

for (final (nome, tema) in [('claro', AppTheme.light), ('escuro', AppTheme.dark)]) {
  test('texto legível no tema $nome', () {
    final c = tema.colorScheme;
    final pares = {
      'texto no fundo': (c.onSurface, tema.scaffoldBackgroundColor),
      'texto no cartão': (c.onSurface, c.surface),
      'secundário no fundo': (c.onSurfaceVariant, tema.scaffoldBackgroundColor),
      'secundário no cartão': (c.onSurfaceVariant, c.surface),
      'botão': (c.onPrimary, c.primary),
      'selo': (c.onSecondary, c.secondary),
      'barra': (tema.appBarTheme.foregroundColor!, tema.appBarTheme.backgroundColor!),
    };
    pares.forEach((par, cores) =>
        expect(contraste(cores.$1, cores.$2), greaterThanOrEqualTo(4.5), reason: par));
  });
}

test('usa as cores da proposta Realeza', () {
  expect(AppTheme.light.colorScheme.primary, const Color(0xFF1D4ED8));
  expect(AppTheme.light.scaffoldBackgroundColor, const Color(0xFFF3F6FC));
  expect(AppTheme.dark.scaffoldBackgroundColor, const Color(0xFF071030));
  expect(AppTheme.light.appBarTheme.backgroundColor, const Color(0xFF0B1F5C));
});
```

- [ ] **Step 2:** `flutter test --no-pub test/ui/tema_realeza_test.dart` deve falhar nas cores.
- [ ] **Step 3:** Implementar em `lib/app_theme.dart`, com um único método privado `_tema(Brightness)` usado por `light` e `dark`; partir de `ColorScheme.fromSeed(seedColor: AppBrand.blue)` e fixar os papéis da tabela com `copyWith`.
- [ ] **Step 4:** O mesmo comando deve passar.
- [ ] **Step 5:** `git commit -m "feat(ui): paleta Realeza clara e escura"`

### Task 2: Transição com profundidade

**Files:**
- Create: `lib/ui/transicao_profundidade.dart`
- Modify: `lib/app_theme.dart`
- Test: `test/ui/transicao_profundidade_test.dart`

**Interfaces:**
- Consumes: `AppTheme.light` (Task 1).
- Produces: `class TransicaoProfundidade extends PageTransitionsBuilder` com construtor `const`, `transitionDuration` e `reverseTransitionDuration` de 420 ms; registrada em `pageTransitionsTheme` para todos os valores de `TargetPlatform`.

Movimento: entrada de `Offset(1, 0)` a zero; saída de zero a `Offset(-0.28, 0)` com opacidade de 1 a 0,4; curva `Cubic(.2, .8, .2, 1)`.

- [ ] **Step 1: Escrever os testes que falham.** Auxiliar `abrir(tester, {bool semAnimacao = false})`: `MaterialApp(theme: AppTheme.light)` com `MediaQuery(disableAnimations: semAnimacao)` no `builder`, tela `Key('inicio')` com botão que empurra `MaterialPageRoute` para a tela `Key('destino')`; toca no botão e faz `pump()`.

```dart
testWidgets('tela nova entra pela direita e a anterior recua', (tester) async {
  await abrir(tester);
  await tester.pump(const Duration(milliseconds: 100));
  expect(tester.getTopLeft(find.byKey(const Key('destino'))).dx, greaterThan(0));
  final anterior = tester.getTopLeft(find.byKey(const Key('inicio'))).dx;
  expect(anterior, lessThan(0));
  expect(anterior, greaterThanOrEqualTo(-0.28 * 800));
  await tester.pumpAndSettle();
  expect(tester.getTopLeft(find.byKey(const Key('destino'))).dx, 0);
});

testWidgets('respeita a opção de remover animações', (tester) async {
  await abrir(tester, semAnimacao: true);
  await tester.pump(const Duration(milliseconds: 50));
  expect(tester.getTopLeft(find.byKey(const Key('destino'))).dx, 0);
});

testWidgets('voltar no meio da animação restaura a tela anterior', (tester) async {
  await abrir(tester);
  await tester.pump(const Duration(milliseconds: 100));
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('destino')), findsNothing);
  expect(tester.getTopLeft(find.byKey(const Key('inicio'))).dx, 0);
});

test('duração de 420 ms em todas as plataformas', () {
  for (final p in TargetPlatform.values) {
    final b = AppTheme.dark.pageTransitionsTheme.builders[p];
    expect(b, isA<TransicaoProfundidade>());
    expect(b!.transitionDuration, const Duration(milliseconds: 420));
  }
});
```

- [ ] **Step 2:** `flutter test --no-pub test/ui/transicao_profundidade_test.dart` deve falhar.
- [ ] **Step 3:** Implementar `buildTransitions<T>` com `SlideTransition` para `animation` e para `secondaryAnimation`, e `FadeTransition` para a saída; devolver `child` quando `MediaQuery.disableAnimationsOf(context)`.
- [ ] **Step 4:** O mesmo comando deve passar.
- [ ] **Step 5:** `git commit -m "feat(ui): transição com profundidade entre telas"`

### Task 3: Verificação e entrega

**Files:**
- Modify: nenhum, salvo correção de legibilidade encontrada na conferência.

- [ ] **Step 1:** `git commit` da correção de atualização do banco já pronta (`lib/db/database_helper.dart`, `test/db/atualizacao_versoes_antigas_test.dart`), em commit separado: `fix(db): preservar dados ao atualizar bancos antigos`. Fazer antes das Tasks 1 e 2.
- [ ] **Step 2:** `flutter test --no-pub` verde; `flutter analyze --no-pub` sem `error` ou `warning`; `dart format` sem mudanças na imagem do CI.
- [ ] **Step 3:** Compilar APK de depuração (pacote `.umpvalidation`, não toca nos dados do app instalado), instalar no aparelho e capturar, em claro e escuro, a tela inicial e uma tela com AppBar.
- [ ] **Step 4:** Enviar a branch, abrir MR, aguardar pipeline verde e integrar no `main` (já autorizado). Se o envio por SSH falhar, pedir que a pessoa execute o `git push`.
- [ ] **Step 5:** Baixar o `v1.0.46`, conferir SHA-256 e assinatura, instalar com `adb install -r` e confirmar que os dados continuam.
