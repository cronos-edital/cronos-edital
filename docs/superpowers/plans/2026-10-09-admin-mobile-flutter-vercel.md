# APK Administrativo Flutter na Vercel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Criar e versionar um aplicativo Flutter administrativo independente, distribuível como APK Android, que opera exclusivamente contra `https://cronoseditais.vercel.app`.

**Architecture:** `tool/admin-mobile/` é um projeto Flutter próprio. A camada `data` contém transporte HTTP e armazenamento do cookie; `domain` modela operações administrativas e o repositório; `ui` usa `ChangeNotifier` e Material 3. O endpoint é uma constante validada e sem configuração do operador.

**Tech Stack:** Flutter/Dart, `http`, `shared_preferences`, Material 3, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-10-09-admin-mobile-vercel-design.md`

## Global Constraints

- Criar somente em `tool/admin-mobile/`; não alterar o app Flutter principal.
- Aceitar somente `https://cronoseditais.vercel.app`, sem path, query, fragment, userinfo ou porta alternativa.
- Não oferecer configuração de endpoint e não conter suporte a Tailscale/HTTP/LAN/loopback.
- Persistir somente `sessao`; nunca senha, token de licença, URL de banco ou chave privada.
- Não registrar cookies, credenciais ou corpos remotos de erro.
- Usar contratos administrativos existentes no serviço `tool/licenciadora/bin/ferramenta_gerar_licenca.dart`.

## Review Focus

- `https://cronoseditais.vercel.app.evil.example` deve ser recusado pelo validador, não tratado como subdomínio válido.
- O valor de sessão Base64URL que termina em `=` deve sobreviver à extração de `Set-Cookie`.
- Em 401 a sessão armazenada deve ser removida; em 403 a UI não pode mostrar texto remoto.
- `ativo` precisa viajar como booleano JSON na atualização de usuário.
- O scanner do APK deve rejeitar qualquer ocorrência de `DATABASE_URL`, `LICENCA_CHAVE_PRIVADA` ou `ADMIN_SENHA`.

---

### Task 1: Inicializar o módulo Flutter administrativo

**Files:**
- Create: `tool/admin-mobile/pubspec.yaml`
- Create: `tool/admin-mobile/analysis_options.yaml`
- Create: `tool/admin-mobile/lib/main.dart`
- Create: `tool/admin-mobile/android/` via `flutter create`
- Create: `tool/admin-mobile/test/project_layout_test.dart`

**Interfaces:**
- Produces: projeto Flutter com package Android `com.cronoseditais.admin`, Material 3 e build debug independente.

- [ ] **Step 1: Escrever `project_layout_test.dart`**

Defina uma constante de identidade do app em `lib/main.dart` e teste título, package lógico e shell Material 3 antes da UI administrativa.

- [ ] **Step 2: Executar o teste RED**

Run: `cd tool/admin-mobile && flutter test test/project_layout_test.dart`

Expected: FAIL porque o projeto e a constante não existem.

- [ ] **Step 3: Criar o projeto Flutter Android mínimo**

Execute `flutter create` no diretório, ajuste `applicationId` para `com.cronoseditais.admin`, inclua `http` e `shared_preferences`, e crie o shell de Material 3 com somente a permissão Android `INTERNET`.

- [ ] **Step 4: Verificar módulo**

Run: `cd tool/admin-mobile && flutter pub get && flutter test test/project_layout_test.dart && flutter analyze && flutter build apk --debug`

Expected: PASS e APK em `build/app/outputs/flutter-apk/app-debug.apk`.

- [ ] **Step 5: Commit**

```bash
git add tool/admin-mobile
git commit -m "feat(admin): criar app Flutter administrativo"
```

### Task 2: Fixar a origem Vercel e transporte de sessão

**Files:**
- Create: `tool/admin-mobile/lib/data/admin_endpoint.dart`
- Create: `tool/admin-mobile/lib/data/admin_transport.dart`
- Create: `tool/admin-mobile/lib/data/session_store.dart`
- Test: `tool/admin-mobile/test/data/admin_endpoint_test.dart`
- Test: `tool/admin-mobile/test/data/admin_transport_test.dart`

**Interfaces:**
- Produces: `AdminEndpoint.canonical`, `AdminEndpoint.validar(String)`, `AdminTransport.send(...)` e `SessionStore.read/write/clear`.
- Consumes: um `http.Client` injetável e `SharedPreferences` injetável para testes.

- [ ] **Step 1: Escrever testes RED de origem**

Aceite somente a origem canônica e rejeite HTTP, Tailscale, loopback, IP, LAN, host alternativo, hostname enganoso, path, query, fragment e userinfo.

- [ ] **Step 2: Escrever testes RED do cookie**

Com cliente HTTP falso, teste login que recebe `Set-Cookie: sessao=<valor-com-padding>; HttpOnly`; a próxima requisição deve enviar apenas `Cookie: sessao=<valor-com-padding>`. Teste logout e remoção de sessão em 401.

- [ ] **Step 3: Executar testes RED**

Run: `cd tool/admin-mobile && flutter test test/data/admin_endpoint_test.dart test/data/admin_transport_test.dart`

Expected: FAIL porque as classes ainda não existem.

- [ ] **Step 4: Implementar endpoint, armazenamento e transporte**

Use o primeiro `=` para separar nome/valor de cookie. Construa URLs exclusivamente a partir de `AdminEndpoint.canonical`; não aceite URL externa no construtor de produção. Erros devem carregar apenas status e categoria segura.

- [ ] **Step 5: Executar testes focados e suíte**

Run: `cd tool/admin-mobile && flutter test test/data/admin_endpoint_test.dart test/data/admin_transport_test.dart && flutter test`

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add tool/admin-mobile/lib/data tool/admin-mobile/test/data
git commit -m "feat(admin): adicionar transporte Vercel seguro"
```

### Task 3: Modelar repositório e operações administrativas

**Files:**
- Create: `tool/admin-mobile/lib/domain/models.dart`
- Create: `tool/admin-mobile/lib/domain/admin_repository.dart`
- Create: `tool/admin-mobile/lib/data/admin_repository_http.dart`
- Test: `tool/admin-mobile/test/data/admin_repository_http_test.dart`

**Interfaces:**
- Produces: `AdminRepository` com `login`, `verificarSessao`, `logout`, usuários, liberação, notificações, configurações e editais.
- Consumes: `AdminTransport` da Task 2.

- [ ] **Step 1: Escrever testes RED de contrato**

Cubra `POST /api/login`, `GET /api/me`, `POST /api/logout`, `GET|POST /api/admin/usuarios`, `PATCH|PUT /api/admin/usuarios/<id>`, `POST /api/admin/usuarios/<id>/liberar`, `POST /api/admin/usuarios/<id>/notificacoes-editais`, `GET|PUT /api/admin/configuracoes`, `GET|POST /api/admin/editais` e `DELETE /api/admin/editais/<id>`.

- [ ] **Step 2: Incluir casos de falha seguros**

Teste que 401 resulta em sessão inválida, 403 em `acessoNegado`, e que o texto remoto não integra o erro de domínio. Teste `ativo` serializado como booleano JSON.

- [ ] **Step 3: Rodar testes RED**

Run: `cd tool/admin-mobile && flutter test test/data/admin_repository_http_test.dart`

Expected: FAIL porque repositório/modelos não existem.

- [ ] **Step 4: Implementar modelos e `AdminRepositoryHttp`**

Modele somente os campos devolvidos pelos handlers atuais. Parseie resposta JSON com validação e deixe o transporte ocultar cookies/corpos de erro.

- [ ] **Step 5: Executar testes e análise**

Run: `cd tool/admin-mobile && flutter test test/data/admin_repository_http_test.dart && flutter test && flutter analyze`

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add tool/admin-mobile/lib/domain tool/admin-mobile/lib/data tool/admin-mobile/test/data
git commit -m "feat(admin): mapear operações administrativas"
```

### Task 4: Construir fluxo e telas administrativas Flutter

**Files:**
- Create: `tool/admin-mobile/lib/ui/admin_view_model.dart`
- Create: `tool/admin-mobile/lib/ui/admin_app.dart`
- Create: `tool/admin-mobile/lib/ui/login_page.dart`
- Create: `tool/admin-mobile/lib/ui/users_page.dart`
- Create: `tool/admin-mobile/lib/ui/settings_page.dart`
- Create: `tool/admin-mobile/lib/ui/editais_page.dart`
- Test: `tool/admin-mobile/test/ui/admin_view_model_test.dart`
- Test: `tool/admin-mobile/test/ui/admin_app_test.dart`

**Interfaces:**
- Produces: `AdminViewModel extends ChangeNotifier`, estados imutáveis de login/sessão/erro e Material 3 para todas as operações suportadas.
- Consumes: `AdminRepository` da Task 3.

- [ ] **Step 1: Escrever testes RED de ViewModel**

Cubra inicialização sem sessão, login administrativo, 401 voltando ao login, 403 com mensagem genérica, logout e atualização das listas após mutações bem-sucedidas.

- [ ] **Step 2: Escrever teste widget RED**

Teste que login aparece sem sessão e que uma sessão administrativa apresenta as seções Usuários, Configurações e Editais sem campo de endpoint.

- [ ] **Step 3: Executar testes RED**

Run: `cd tool/admin-mobile && flutter test test/ui/admin_view_model_test.dart test/ui/admin_app_test.dart`

Expected: FAIL porque ViewModel e widgets não existem.

- [ ] **Step 4: Implementar ViewModel e UI**

Use `ListenableBuilder`/`AnimatedBuilder` com estado único. Ofereça criação, edição, ativação, liberação e envio de notificação de usuário; leitura/gravação de configurações; cadastro e confirmação de exclusão de edital. Não exponha endpoint, cookie ou resposta remota.

- [ ] **Step 5: Executar testes, análise e build**

Run: `cd tool/admin-mobile && flutter test && flutter analyze && flutter build apk --debug`

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add tool/admin-mobile/lib/ui tool/admin-mobile/test/ui tool/admin-mobile/lib/main.dart
git commit -m "feat(admin): criar interface Flutter administrativa"
```

### Task 5: Auditar APK e validar a Vercel

**Files:**
- Create: `tool/admin-mobile/tool/verify_apk.dart`
- Create: `tool/admin-mobile/test/tool/verify_apk_test.dart`
- Create: `tool/admin-mobile/README.md`

**Interfaces:**
- Produces: `dart run tool/verify_apk.dart <apk>` que falha em marcadores proibidos e documentação de distribuição interna sem credenciais.

- [ ] **Step 1: Escrever teste RED do scanner**

Crie APK/ZIP sintético que contenha cada marcador proibido e confirme falha; um ZIP limpo deve passar sem imprimir conteúdo.

- [ ] **Step 2: Rodar teste RED**

Run: `cd tool/admin-mobile && flutter test test/tool/verify_apk_test.dart`

Expected: FAIL porque o scanner não existe.

- [ ] **Step 3: Implementar scanner e README**

O scanner deve examinar ZIP/APK, retornar status não-zero para marcador proibido e não exibir arquivo ou conteúdo sensível. README deve documentar a origem Vercel e comandos de build sem credenciais.

- [ ] **Step 4: Rodar verificação completa e probes remotos**

Run:
```bash
cd tool/admin-mobile
flutter test
flutter analyze
flutter build apk --debug
dart run tool/verify_apk.dart build/app/outputs/flutter-apk/app-debug.apk
curl --fail --silent --show-error https://cronoseditais.vercel.app/api/me
curl --silent --show-error --output /dev/null --write-out '%{http_code}\n' https://cronoseditais.vercel.app/api/admin/usuarios
```

Expected: comandos Flutter e scanner PASS; `/api/me` HTTP 200 JSON; rota administrativa anônima HTTP 401.

- [ ] **Step 5: Commit**

```bash
git add tool/admin-mobile
git commit -m "test(admin): verificar artefato Flutter"
```
