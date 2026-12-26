# Vitrine de uma tela: plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** trocar o `index.html` do site por uma vitrine sem rolagem, com telas reais do app.

**Architecture:** um `index.html` estático, sem build, com quatro imagens do app. As imagens saem de um teste Flutter temporário que renderiza as telas com dados fictícios.

**Tech Stack:** HTML, CSS, JavaScript sem bibliotecas; Flutter 3.44.9 (`~/development/flutter-3.44.9`) para as capturas; Chrome headless para conferência.

**Spec:** `docs/superpowers/specs/2026-12-25-site-vitrine-design.md`

## Global Constraints

- Sem rolagem a partir de 1024 x 640; no celular, rolagem curta é aceitável.
- Abas `Edital`, `Cronograma`, `Cronômetro`, `Revisão`; sem troca automática.
- Cores e fontes atuais (variáveis CSS do `index.html`, Sora e IBM Plex Sans).
- `privacidade.html`, `termos.html`, `version.json` e `app/` não mudam.
- Sem link para AppImage, formulário ou medição de visitas.
- Textos não prometem o que o app não faz: gratuito, sem anúncios, offline, sem conta, MIT.
- Repositório do site: clonar `cronos-edital/cronos-edital.github.io`; push com o token da conta `cronos-edital` do `gh`.

## Review Focus

- `version.json` ausente ou inválido: botão continua apontando para `releases/latest/download/app-release.apk`, sem texto "undefined".
- JavaScript desligado: a primeira tela e o botão de baixar aparecem.
- Janela baixa (1366 x 600): o botão de baixar continua visível; se faltar espaço, a página rola em vez de cortar.
- Celular de 360 px: nada estoura na horizontal.
- Teclado: abas trocam com setas; o painel "Instalar" fecha com Esc e devolve o foco.

---

### Task 1: Capturas das telas

**Files:**
- Create (temporário, não commitar): `test/capturas_site_test.dart` no app
- Create: `img/edital.png`, `img/cronograma.png`, `img/cronometro.png`, `img/revisao.png` no site

**Interfaces:**
- Consumes: semeadura de `test/desktop/telas_desktop_test.dart`; `TelaEdital(concurso:)`, `TelaCronograma(concurso:)`, `CronometroScreen(concursoIdInicial:)`, `TelaEstudoFlashcards(concursoId:, cards:, titulo:)`.
- Produces: quatro PNG de 780 x 1688 (390 x 844 em 2x).

- [ ] **Step 1:** escrever o teste com `TargetPlatform.android`, fontes Roboto e MaterialIcons carregadas por `FontLoader`, concurso fictício "Concurso Exemplo" com várias matérias, e `matchesGoldenFile` por tela.
- [ ] **Step 2:** `flutter test --update-goldens test/capturas_site_test.dart`. Esperado: PASS e quatro PNG.
- [ ] **Step 3:** abrir cada PNG e conferir: texto legível (sem retângulos no lugar das letras), sem faixa de estouro, sem dado pessoal.
- [ ] **Step 4:** copiar para `img/` no site e apagar o teste; `git status` do app fica sem o arquivo.

### Task 2: Vitrine

**Files:**
- Modify: `index.html` (reescrever) no site
- Create: `og.png` (1200 x 630) no site
- Test: `conferir.py` no scratchpad (não vai para o site)

**Interfaces:**
- Consumes: `img/*.png`; `version.json` (`version`, `sizeBytes`, `sha256`, `downloadUrl`).
- Produces: `#baixar` (link do APK), `[role=tab]` x4, `[role=tabpanel]`, `dialog#instalar`.

- [ ] **Step 1:** escrever `conferir.py`, que abre a página no Chrome headless (DevTools) e verifica: em 1024x640 e 1440x900, `scrollHeight <= innerHeight`; em 360x780, `scrollWidth <= 360`; `#baixar` visível; 4 abas; seta direita muda a aba selecionada e o `src` visível; sem `version.json`, `#baixar` termina em `app-release.apk` e o corpo não contém `undefined`.
- [ ] **Step 2:** rodar contra o `index.html` atual. Esperado: FAIL (há rolagem e não há abas).
- [ ] **Step 3:** reescrever o `index.html` conforme o desenho da spec, mantendo o script que lê `version.json`; incluir `og:title`, `og:description`, `og:image` com URL absoluta.
- [ ] **Step 4:** gerar `og.png` a partir de um HTML temporário capturado no Chrome headless.
- [ ] **Step 5:** `python3 conferir.py`. Esperado: tudo OK. Conferir capturas em 1440x900 e 360x780 a olho.
- [ ] **Step 6:** commit no site: `feat(site): vitrine de uma tela com telas do app`.

### Task 3: Publicação

- [ ] **Step 1:** `git push` para `main`.
- [ ] **Step 2:** aguardar o GitHub Pages e rodar `conferir.py` contra `https://cronos-edital.github.io/`. Esperado: tudo OK.
