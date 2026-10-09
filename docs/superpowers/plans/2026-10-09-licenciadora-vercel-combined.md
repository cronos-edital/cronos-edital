# Licenciadora Vercel Combined Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Publicar o painel administrativo e a API no único Container Vercel com Neon, e fazer o APK Android aceitar exclusivamente o host canônico Vercel.

**Architecture:** O código Dart da licenciadora em `tool/licenciadora` será a fonte do Container Vercel e executará em `SERVICE_MODE=combined`, usando `DATABASE_URL` TLS. A política de rotas existente preserva as superfícies pública, de assinante e administrativa no mesmo host, com controle de papel na aplicação. O cliente Android continuará usando o host canônico e passará a recusar endpoints HTTPS alternativos que poderiam desviar cookies de sessão.

**Tech Stack:** Dart 3.12.2 no CI, Flutter, PostgreSQL/Neon, Docker Container Vercel, Vercel CLI, Android Gradle.

**Spec:** `docs/superpowers/specs/2026-10-09-licenciadora-vercel-combined-design.md`

## Global Constraints

- O host canônico é exatamente `https://cronoseditais.vercel.app`.
- Production e Preview devem usar `SERVICE_MODE=combined`, `DATABASE_URL` TLS, `LICENCA_CHAVE_PRIVADA`, `ADMIN_EMAIL` e `ADMIN_SENHA` como variáveis Vercel.
- Valores de segredo não entram em Git, logs, imagens, artefatos ou arquivos `.env` enviados no build.
- O Neon é a única fonte de dados; não criar SQLite, volume ou cópia local.
- Não ativar Vercel SSO: o aplicativo Android consome as APIs do mesmo host.
- Publicar pelo remoto SSH `origin`; não tocar nas alterações não relacionadas do worktree atual.
- Não instalar o APK em aparelho sem confirmação explícita do operador.

## Review Focus

- Uma base HTTPS em `localhost`, Tailscale ou domínio parecido deve ser recusada antes de qualquer cookie de sessão ser enviado.
- `SERVICE_MODE=combined` sem qualquer um dos três segredos administrativos deve falhar no startup.
- Uma rota `/api/admin/**` anônima deve retornar 401/403 sem dados operacionais, enquanto `/catalog.json` continua público.
- A imagem Container não pode carregar `.env`, `.dart_tool`, estado SQLite ou URL do banco.
- O alias `cronoseditais.vercel.app` deve apontar ao deployment verificado, não apenas existir uma URL de deployment Ready.

---

### Task 1: Fixar a origem Android no host Vercel

**Files:**
- Modify: `lib/servicos/assinante_service.dart:103-125`
- Modify: `test/assinante_service_test.dart:7-27`

**Interfaces:**
- Consumes: `const String kPainelAssinanteUrl = 'https://cronoseditais.vercel.app'`.
- Produces: `AssinanteService assinanteServicePara({required String baseUrl})`, que aceita somente essa origem HTTPS sem caminho, consulta ou credencial.

- [ ] **Step 1: Escrever testes que aceitem somente a origem canônica e recusem hosts HTTPS alternativos**

```dart
test('aceita apenas a origem canônica da Vercel', () {
  expect(
    assinanteServicePara(baseUrl: kPainelAssinanteUrl).rotaLogin,
    'https://cronoseditais.vercel.app/api/login',
  );
});

test('rejeita host HTTPS alternativo', () {
  for (final baseUrl in [
    'https://localhost',
    'https://100.115.100.80:8787',
    'https://fedora.tail14818a.ts.net',
    'https://exemplo.app',
  ]) {
    expect(() => assinanteServicePara(baseUrl: baseUrl), throwsArgumentError);
  }
});
```

- [ ] **Step 2: Executar o teste focalizado e verificar que o caso de host alternativo falha**

Run: `flutter test test/assinante_service_test.dart`

Expected: FAIL porque a validação atual aceita qualquer origem HTTPS sem caminho.

- [ ] **Step 3: Restringir `assinanteServicePara` em `lib/servicos/assinante_service.dart` à comparação exata com `kPainelAssinanteUrl` após validar a URI**

Preservar as validações existentes de HTTPS, host, caminho, query e userInfo. Comparar a URL normalizada com a constante antes de construir `AssinanteService`; manter `AssinanteService` injetável para o cliente fake dos testes de cookie.

- [ ] **Step 4: Executar o teste focalizado e o analisador**

Run: `flutter test test/assinante_service_test.dart && flutter analyze lib/servicos/assinante_service.dart test/assinante_service_test.dart`

Expected: PASS sem diagnósticos.

- [ ] **Step 5: Commit**

```bash
git add lib/servicos/assinante_service.dart test/assinante_service_test.dart
git commit -m "fix(app): fixar licença na origem Vercel"
```

### Task 2: Blindar a configuração combinada e o contexto do Container

**Files:**
- Modify: `tool/licenciadora/test/configuracao_servico_test.dart:99-110`
- Modify: `tool/licenciadora/.env.example:1-27`
- Modify: `tool/licenciadora/README.md:64-124`
- Verify: `tool/licenciadora/.dockerignore:1-10`
- Verify: `tool/licenciadora/.vercelignore:1-10`

**Interfaces:**
- Consumes: `ServiceConfiguration.fromEnvironment(Map<String, String>)` em `tool/licenciadora/lib/configuracao_servico.dart`.
- Produces: configuração de produção documentada como `combined` e um teste que prova que `combined` exige `DATABASE_URL`, chave, e-mail e senha.

- [ ] **Step 1: Acrescentar casos ausentes ao teste de `combined`**

```dart
test('rejeita segredo administrativo ausente no modo combinado', () {
  for (final missing in const [
    'LICENCA_CHAVE_PRIVADA',
    'ADMIN_EMAIL',
    'ADMIN_SENHA',
  ]) {
    final environment = <String, String>{
      'SERVICE_MODE': 'combined',
      'DATABASE_URL': _databaseUrl,
      'LICENCA_CHAVE_PRIVADA': 'chave',
      'ADMIN_EMAIL': 'admin@example.test',
      'ADMIN_SENHA': 'senha-segura',
    }..remove(missing);
    expect(() => ServiceConfiguration.fromEnvironment(environment), throwsA(isA<StateError>()));
  }
});
```

- [ ] **Step 2: Executar o teste e verificar que falha antes da correção se o comportamento não estiver protegido**

Run: `dart test test/configuracao_servico_test.dart`

Expected: PASS se a validação existente já satisfizer o contrato; registrar que se trata de teste de regressão, sem alterar a lógica aprovada.

- [ ] **Step 3: Atualizar `.env.example` e `README.md` para declarar Vercel + Neon como única operação de produção**

Remover instruções que mandem executar o painel em Docker/localhost. Manter exemplos sem valores reais. Documentar que `combined` exige os cinco nomes de variáveis Vercel, que SSO não pode ser ativado e que Docker é somente build local, não runtime administrativo.

- [ ] **Step 4: Verificar exclusão de segredos e estado no contexto do Container**

Run: `python3 -c "from pathlib import Path; required={'.env','.env.*','.dart_tool','data','.vercel'}; lines=set(Path('.dockerignore').read_text().splitlines()); assert required <= lines; assert lines == set(Path('.vercelignore').read_text().splitlines())" && docker build -t licenciadora-vercel-combined .`

Expected: exit 0; a imagem compila sem receber `.env` ou `data`.

- [ ] **Step 5: Executar a suíte da licenciadora**

Run: `dart test && dart analyze`

Expected: PASS sem falhas.

- [ ] **Step 6: Commit**

```bash
git add tool/licenciadora/.env.example tool/licenciadora/README.md tool/licenciadora/test/configuracao_servico_test.dart
git commit -m "docs(licenciadora): operar painel pela Vercel"
```

### Task 3: Publicar o Container combinado e validar limites de autorização

**Files:**
- Verify: `tool/licenciadora/Dockerfile:1-15`
- Verify: `tool/licenciadora/lib/configuracao_servico.dart:18-61`
- Verify: `tool/licenciadora/lib/politica_rotas.dart:51-117`
- Verify: `tool/licenciadora/bin/ferramenta_gerar_licenca.dart:40-176`

**Interfaces:**
- Consumes: imagem `licenciadora-vercel-combined`, projeto Vercel `licenciadora`, e aliases `cronoseditais.vercel.app` / `licenciadora.vercel.app`.
- Produces: deployment Production em `combined` e aliases apontando ao deployment que passou os probes.

- [ ] **Step 1: Verificar os nomes de variáveis Vercel em Production e Preview sem imprimir valores**

Run: `npx --yes vercel@latest env ls production --project licenciadora --scope almeidacof-7306 && npx --yes vercel@latest env ls preview --project licenciadora --scope almeidacof-7306`

Expected: os cinco nomes obrigatórios aparecem em ambos os ambientes. Se `LICENCA_CHAVE_PRIVADA`, `ADMIN_EMAIL` ou `ADMIN_SENHA` estiverem ausentes, obter seus valores somente do cofre autorizado e adicioná-los sem imprimi-los; parar se esse cofre não estiver disponível.

- [ ] **Step 2: Recriar somente as variáveis necessárias em Production e Preview**

Para cada valor autorizado, remover o nome no ambiente correspondente e adicionar novamente com `npx --yes vercel@latest env add ... --value "$VALUE" --yes`. Definir `SERVICE_MODE` exatamente como `combined`; preservar `DATABASE_URL` TLS do Neon. Listar somente nomes após a escrita.

- [ ] **Step 3: Fazer deploy Production e apontar aliases canônicos explicitamente**

Run: `npx --yes vercel@latest --prod --yes --project licenciadora --scope almeidacof-7306` seguido de `npx --yes vercel@latest alias set <deployment-url> cronoseditais.vercel.app --scope almeidacof-7306` e do alias `licenciadora.vercel.app`.

Expected: deployment `Ready` com Framework Preset `Container`; aliases mostram a nova URL de deployment.

- [ ] **Step 4: Executar probes externos de recurso público e acessos recusados**

Run:

```bash
curl --fail --silent --show-error https://cronoseditais.vercel.app/catalog.json
curl --silent --show-error --output /dev/null --write-out '%{http_code}\n' https://cronoseditais.vercel.app/api/me
curl --silent --show-error --output /dev/null --write-out '%{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"email":"invalid@example.test","senha":"wrong"}' https://cronoseditais.vercel.app/api/login
curl --silent --show-error --output /dev/null --write-out '%{http_code}\n' https://cronoseditais.vercel.app/api/admin/usuarios
```

Expected: catálogo JSON válido; `/api/me` retorna 200 anônimo; login inválido retorna 401; rota administrativa sem sessão retorna 401/403 e não HTML de proteção Vercel.

- [ ] **Step 5: Validar painel e fluxo administrativo não destrutivo com credenciais autorizadas**

Fazer login no painel pelo host canônico, confirmar `/api/me` com papel `ADMIN` e fazer somente uma leitura de `/api/admin/usuarios`. Confirmar que a mesma operação não muda contagens do Neon. Não criar, remover ou emitir licença de produção neste teste.

- [ ] **Step 6: Commit de metadados de deployment somente se houver arquivo de release previsto pelo repositório**

Não versionar `.vercel/`, valores de ambiente, URLs com token ou saída de probes. Se nenhum arquivo de release for alterado, não criar commit vazio.

### Task 4: Construir o APK Android após o corte Vercel

**Files:**
- Verify: `lib/servicos/assinante_service.dart:103-125`
- Verify: `test/assinante_service_test.dart:7-55`
- Artifact: `build/app/outputs/flutter-apk/app-release.apk`

**Interfaces:**
- Consumes: deployment Vercel verificado e cliente Android fixado em `kPainelAssinanteUrl`.
- Produces: APK release assinado que aponta para `https://cronoseditais.vercel.app`.

- [ ] **Step 1: Executar testes Flutter de regressão do cliente e a suíte relevante**

Run: `flutter test test/assinante_service_test.dart && flutter test`

Expected: PASS; o teste prova cookie com padding e origem Vercel canônica.

- [ ] **Step 2: Rodar análise e build release com a configuração de assinatura autorizada, sem imprimir segredos**

Run: usar um parser dotenv não-shell que libere somente as variáveis de assinatura necessárias para `flutter build apk --release`.

Expected: build retorna exit 0 e cria `build/app/outputs/flutter-apk/app-release.apk`.

- [ ] **Step 3: Inspecionar o artefato sem instalar**

Run: `<android-sdk>/build-tools/<version>/aapt dump badging build/app/outputs/flutter-apk/app-release.apk && apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk`

Expected: pacote `com.cronosedital.app`, versão acima da instalada quando aplicável, e certificado autorizado.

- [ ] **Step 4: Conferir a árvore depois do build e preservar somente o artefato fora do Git**

Run: `git status --short && test -f build/app/outputs/flutter-apk/app-release.apk`

Expected: o APK existe, nenhuma credencial ou arquivo gerado não intencional está preparado para commit, e o commit do código Android continua sendo o da Task 1.

### Task 5: Retirar a infraestrutura local após aceitação

**Files:**
- Verify: `/home/henrique/GIT/licenciadora-admin/compose.yaml`
- Verify: configuração `tailscale serve` do host

**Interfaces:**
- Consumes: aliases Vercel, painel e Android verificados.
- Produces: ausência do container administrativo local e de seu proxy Tailscale, sem tocar no Neon.

- [ ] **Step 1: Confirmar novamente o host canônico e o container alvo**

Run: `curl --fail --silent --show-error https://cronoseditais.vercel.app/api/me && docker compose -f /home/henrique/GIT/licenciadora-admin/compose.yaml ps && tailscale serve status`

Expected: endpoint Vercel 200 e identificação explícita de `licenciadora-admin-painel-1`/proxy antes da alteração de estado.

- [ ] **Step 2: Parar e remover apenas o serviço administrativo local, sem volumes**

Run: `docker compose -f /home/henrique/GIT/licenciadora-admin/compose.yaml down`

Expected: container e rede removidos; nenhum volume PostgreSQL/SQLite apagado e nenhum comando `down -v` executado.

- [ ] **Step 3: Remover a regra Tailscale Serve do painel e verificar a ausência local**

Run: remover somente o proxy que encaminha a porta 8787 e executar `tailscale serve status`, `docker ps -a --filter name=licenciadora-admin-painel-1`, e novo `curl` à Vercel.

Expected: proxy e container ausentes; API Vercel continua 200.

- [ ] **Step 4: Atualizar o mapa Graft e documentação operacional, então commitar somente arquivos versionados**

Registrar que Vercel + Neon é a operação de produção e que a topologia local foi retirada. Não adicionar a árvore `graft/` não rastreada por `git add .`.

- [ ] **Step 5: Publicar pelo SSH e verificar a referência remota**

Run: `git push origin <branch>` seguido de `git ls-remote --heads origin <branch>`.

Expected: a referência remota aponta ao commit verificado; não usar o remoto HTTP.
