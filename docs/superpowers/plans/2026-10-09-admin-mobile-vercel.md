# APK Administrativo Kotlin na Vercel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restaurar o APK Kotlin administrativo como módulo versionado e fazê-lo operar somente contra a origem administrativa canônica da Vercel.

**Architecture:** `tool/admin-mobile/` será um Gradle root Android independente, com UI Compose, uma origem HTTP imutável e cliente OkHttp que persiste somente o cookie `sessao` em armazenamento protegido. As rotas do serviço Vercel em `SERVICE_MODE=combined` continuam sendo a fronteira de autorização; o APK não conhece banco, chave de licença ou URL alternativa.

**Tech Stack:** Kotlin, Android Gradle Plugin, Jetpack Compose, OkHttp, AndroidX Security Crypto, JUnit, MockWebServer.

**Spec:** `docs/superpowers/specs/2026-10-09-admin-mobile-vercel-design.md`

## Global Constraints

- Criar somente em `tool/admin-mobile/`; não modificar o aplicativo Flutter.
- Origem permitida e compilada: `https://cronoseditais.vercel.app` exatamente.
- Rejeitar HTTP, Tailscale, loopback, IP, LAN, host público alternativo, path, query, fragment e userinfo.
- Persistir exclusivamente o valor do cookie `sessao`, protegido; nunca persistir senha.
- Não incluir ou registrar `DATABASE_URL`, `LICENCA_CHAVE_PRIVADA`, `ADMIN_SENHA` ou outra credencial.
- Consumir as rotas existentes: `POST /api/login`, `POST /api/logout`, `GET /api/me`, `/api/admin/usuarios`, `/api/admin/configuracoes`, `/api/admin/editais` e notificação de usuário.

## Review Focus

- Uma URL HTTPS visualmente semelhante, como `https://cronoseditais.vercel.app.evil.example`, deve ser recusada antes de rede.
- Resposta `Set-Cookie` com atributos deve persistir e reenviar somente `sessao=<valor>`.
- `401` deve apagar a sessão e voltar ao login; `403` não deve expor corpo remoto.
- Ações que alteram usuário devem serializar `ativo` como booleano JSON, não string.
- O APK construído não pode conter marcadores de segredos de infraestrutura.

---

### Task 1: Criar módulo Android Kotlin isolado

**Files:**
- Create: `tool/admin-mobile/settings.gradle.kts`
- Create: `tool/admin-mobile/build.gradle.kts`
- Create: `tool/admin-mobile/gradle.properties`
- Create: `tool/admin-mobile/app/build.gradle.kts`
- Create: `tool/admin-mobile/app/src/main/AndroidManifest.xml`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/MainActivity.kt`
- Test: `tool/admin-mobile/app/src/test/kotlin/com/cronoseditais/admin/ProjectLayoutTest.kt`

**Interfaces:**
- Produces: módulo `com.cronoseditais.admin` compilável isoladamente com `./gradlew :app:testDebugUnitTest` e `./gradlew :app:assembleDebug`.

- [ ] **Step 1: Escrever `ProjectLayoutTest` para a identidade e origem do módulo**

Teste a constante de package/atividade exposta pelo módulo e a presença da permissão `INTERNET`, sem exigir o app Flutter.

- [ ] **Step 2: Rodar o teste para confirmar que falha por módulo ausente**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest --tests '*ProjectLayoutTest'`

Expected: FAIL porque o Gradle root e a classe ainda não existem.

- [ ] **Step 3: Criar o Gradle root e o aplicativo Compose mínimo**

Use Kotlin e JDK compatíveis com o ambiente instalado. Configure `applicationId = "com.cronoseditais.admin"`, Activity launcher, Compose e somente a permissão `INTERNET`.

- [ ] **Step 4: Rodar teste e build debug**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest :app:assembleDebug`

Expected: PASS e `app/build/outputs/apk/debug/app-debug.apk` existe.

- [ ] **Step 5: Commit**

```bash
git add tool/admin-mobile
git commit -m "feat(admin): criar módulo Android Kotlin"
```

### Task 2: Fixar e validar a origem Vercel

**Files:**
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/network/AdminEndpoint.kt`
- Test: `tool/admin-mobile/app/src/test/kotlin/com/cronoseditais/admin/network/AdminEndpointTest.kt`

**Interfaces:**
- Produces: `AdminEndpoint.origin: HttpUrl` e `AdminEndpoint.parse(raw: String): Result<HttpUrl>`.
- Consumes: nenhuma configuração externa; todo chamador recebe a mesma `origin`.

- [ ] **Step 1: Escrever testes de aceitação e rejeição de endpoint**

Cobrir `https://cronoseditais.vercel.app` como único valor aceito e rejeitar Tailscale, HTTP, `localhost`, IP, hostname alternativo, subdomínio enganoso, path, query, fragment e userinfo.

- [ ] **Step 2: Rodar teste RED**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest --tests '*AdminEndpointTest'`

Expected: FAIL porque `AdminEndpoint` ainda não existe.

- [ ] **Step 3: Implementar `AdminEndpoint` sem endpoint configurável**

Construa a origem com `HttpUrl`, compare os componentes normalizados contra a constante canônica e nunca exponha uma API que aceite URL arbitrária em produção.

- [ ] **Step 4: Rodar testes de endpoint e suíte unitária**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest --tests '*AdminEndpointTest' && ./gradlew :app:testDebugUnitTest`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add tool/admin-mobile/app/src/main tool/admin-mobile/app/src/test
git commit -m "feat(admin): fixar origem Vercel"
```

### Task 3: Implementar sessão e contratos HTTP administrativos

**Files:**
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/session/SessionStore.kt`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/network/AdminApi.kt`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/model/*.kt`
- Test: `tool/admin-mobile/app/src/test/kotlin/com/cronoseditais/admin/network/AdminApiTest.kt`
- Test: `tool/admin-mobile/app/src/test/kotlin/com/cronoseditais/admin/session/SessionStoreTest.kt`

**Interfaces:**
- Produces: `AdminApi.login(email, senha)`, `me()`, `logout()`, `listarUsuarios()`, `criarUsuario(...)`, `atualizarUsuario(...)`, `liberarUsuario(id)`, `listarConfiguracoes()`, `salvarConfiguracoes(...)`, `listarEditais()`, `salvarEdital(...)`, `excluirEdital(id)` e `notificarUsuario(id, editalId)`.
- Consumes: `AdminEndpoint.origin`, `SessionStore`.

- [ ] **Step 1: Escrever testes MockWebServer para autenticação e cookie**

Testar `POST /api/login` com `email` e `senha`; extrair somente `sessao`, enviar somente esse cookie em `GET /api/me`, e `POST /api/logout` remover o estado local.

- [ ] **Step 2: Escrever testes de contrato e falha segura**

Verificar métodos, paths e payloads das rotas administrativas, incluindo `ativo` booleano. Cobrir `401` apagando sessão e `403` retornando erro genérico, sem corpo remoto.

- [ ] **Step 3: Rodar testes RED**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest --tests '*AdminApiTest' --tests '*SessionStoreTest'`

Expected: FAIL porque o cliente e armazenamento não existem.

- [ ] **Step 4: Implementar armazenamento protegido e cliente OkHttp**

Use `EncryptedSharedPreferences` (ou substituto AndroidX Security disponível) para o valor `sessao`. Parseie cookies pelo primeiro `=`, descarte atributos e não registre headers ou corpo de erro. Modele os JSONs pelas respostas atuais de `ferramenta_gerar_licenca.dart:103-142` e `:219-374`.

- [ ] **Step 5: Rodar testes focados e suíte unitária**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest`

Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add tool/admin-mobile/app/src/main tool/admin-mobile/app/src/test
git commit -m "feat(admin): adicionar cliente Vercel autenticado"
```

### Task 4: Restaurar UI Compose administrativa

**Files:**
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/ui/AdminController.kt`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/ui/AdminApp.kt`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/ui/screens/LoginScreen.kt`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/ui/screens/UsersScreen.kt`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/ui/screens/SettingsScreen.kt`
- Create: `tool/admin-mobile/app/src/main/kotlin/com/cronoseditais/admin/ui/screens/EditaisScreen.kt`
- Test: `tool/admin-mobile/app/src/test/kotlin/com/cronoseditais/admin/ui/AdminControllerTest.kt`

**Interfaces:**
- Produces: uma única `StateFlow<AdminUiState>` para login, sessão, listas e estado seguro de erro.
- Consumes: métodos de `AdminApi` da Task 3.

- [ ] **Step 1: Escrever testes de estado RED**

Cobrir inicialização sem sessão, login bem-sucedido, `401` retornando ao login, `403` genérico, atualização da lista após resposta de sucesso e ausência de corpo HTTP no estado exibível.

- [ ] **Step 2: Rodar teste RED**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest --tests '*AdminControllerTest'`

Expected: FAIL porque controller/estado ainda não existem.

- [ ] **Step 3: Implementar controller e telas**

Implemente login/logout e operações de usuários, liberação, notificações, configurações e editais. Mantenha confirmações antes de exclusão e não permita editar a origem do serviço.

- [ ] **Step 4: Rodar testes e build debug**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest :app:assembleDebug`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add tool/admin-mobile/app/src/main tool/admin-mobile/app/src/test
git commit -m "feat(admin): restaurar interface administrativa"
```

### Task 5: Validar artefato e contrato remoto

**Files:**
- Create: `tool/admin-mobile/scripts/verify-apk.sh`
- Create: `tool/admin-mobile/README.md`
- Test: `tool/admin-mobile/app/src/test/kotlin/com/cronoseditais/admin/ArtifactPolicyTest.kt`

**Interfaces:**
- Produces: `scripts/verify-apk.sh <apk>` que falha para marcadores proibidos e documentação de build interno sem segredo.

- [ ] **Step 1: Escrever teste RED do scanner de artefato**

Use ZIP sintético contendo `DATABASE_URL`, `LICENCA_CHAVE_PRIVADA` e `ADMIN_SENHA`; o scanner deve falhar. Um ZIP limpo deve passar.

- [ ] **Step 2: Rodar o teste RED**

Run: `cd tool/admin-mobile && ./gradlew :app:testDebugUnitTest --tests '*ArtifactPolicyTest'`

Expected: FAIL porque o scanner ainda não existe.

- [ ] **Step 3: Implementar scanner e documentação**

O script deve examinar conteúdos do APK/ZIP sem imprimir dados. Documente build, localização do APK e que o serviço é `https://cronoseditais.vercel.app`, sem credenciais.

- [ ] **Step 4: Rodar validação completa e probes Vercel**

Run:
```bash
cd tool/admin-mobile
./gradlew :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
./scripts/verify-apk.sh app/build/outputs/apk/debug/app-debug.apk
curl --fail --silent --show-error https://cronoseditais.vercel.app/api/me
curl --silent --show-error --output /dev/null --write-out '%{http_code}\n' https://cronoseditais.vercel.app/api/admin/usuarios
```

Expected: Gradle PASS; scanner PASS; `/api/me` HTTP 200 JSON; rota administrativa anônima HTTP 401.

- [ ] **Step 5: Commit**

```bash
git add tool/admin-mobile
git commit -m "test(admin): verificar APK administrativo"
```
