# Modo Foco Assistido Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Persistir sessões de estudo entre recriações do Flutter e oferecer controles por notificação Android sem monitorar ou bloquear outros aplicativos.

**Architecture:** Uma máquina de estados Dart calcula duração por timestamps e persiste um snapshot versionado. No Android, um `MethodChannel` espelha esse snapshot em preferências nativas; `NotificationManager` e um `BroadcastReceiver` processam ações mesmo sem engine Flutter. Ao retomar, o Flutter reconcilia snapshots por `updatedAt` e registra encerramentos pendentes uma única vez.

**Tech Stack:** Flutter/Dart, `AppStorage`, `MethodChannel`, Kotlin, Android `NotificationManager`, `BroadcastReceiver`, JUnit 4.

**Spec:** `docs/superpowers/specs/2026-10-13-modo-foco-assistido-design.md`

## Global Constraints

- Núcleo multiplataforma; notificação somente Android.
- Modo foco opt-in e desligado por padrão.
- Swipe da tela de recentes não encerra sessão ou remove notificação.
- Reinício do aparelho não recria notificação; recuperação ocorre na próxima abertura.
- Não adicionar `AccessibilityService`, `DeviceAdminReceiver`, `SYSTEM_ALERT_WINDOW`, `QUERY_ALL_PACKAGES`, `PACKAGE_USAGE_STATS` ou `RECEIVE_BOOT_COMPLETED`.
- Não adicionar `ForegroundService`.
- Duração usa timestamps; ticks atualizam somente apresentação.
- Sessão histórica usa ID estável e deve ser idempotente.
- Não alterar nem descartar mudanças locais preexistentes.
- Não criar commits sem autorização explícita do usuário.

## Review Focus

- Relógio alterado para trás: duração nunca fica negativa nem diminui abaixo do acumulado; coberto na Task 1.
- Ação `Encerrar` repetida ou reabertura após crash: histórico contém somente um ID; coberto na Task 2.
- Snapshots Dart e Android com mesmo `updatedAt`: `encerradaPendente` vence `pausada`, que vence `executando`; coberto na Task 2.
- JSON nativo inválido ou versão desconhecida: estado transitório e notificação são removidos sem criar histórico; coberto nas Tasks 3 e 4.
- Recriação da UI com sessão ativa: nenhum segundo é contado duas vezes e controles exibem estado reconciliado; coberto nas Tasks 5 e 6.

---

### Task 1: Modelo e repositório persistente

**Files:**
- Create: `lib/domain/models/sessao_foco.dart`
- Create: `lib/servicos/sessao_foco_repository.dart`
- Test: `test/sessao_foco_model_test.dart`
- Test: `test/servicos/sessao_foco_repository_test.dart`

**Interfaces:**
- Produces: `enum EstadoSessaoFoco { executando, pausada, encerradaPendente }`.
- Produces: `SessaoFoco.fromJson(Map<String, dynamic>)`, `toJson()`, `duracaoEm(DateTime)`, `pausar(DateTime, String)`, `retomar(DateTime, String)` e `encerrar(DateTime, String)`.
- Produces: `abstract interface class SessaoFocoRepository` com `ler()`, `salvar(SessaoFoco)` e `remover()`.
- Produces: `AppStorageSessaoFocoRepository`, usando a chave `ct_sessao_foco_ativa` e JSON versionado com `schemaVersion: 1`.

- [ ] **Step 1: Escrever testes falhos do modelo**

Cobrir round-trip completo, rejeição de IDs vazios, `schemaVersion != 1`, transições válidas, transições idempotentes, cálculo executando/pausado/encerrado e relógio anterior à última retomada.

- [ ] **Step 2: Executar teste do modelo e confirmar RED**

Run: `flutter test test/sessao_foco_model_test.dart`
Expected: FAIL porque `SessaoFoco` não existe.

- [ ] **Step 3: Implementar modelo imutável**

Campos exatos: `schemaVersion`, `id`, `concursoId`, `concursoNome`, `materiaId`, `materiaNome`, `topicoId`, `estado`, `iniciadoEm`, `duracaoAcumuladaSegundos`, `retomadoEm`, `updatedAt`, `origemUltimaTransicao`, `modoFocoAtivo` e `historicoRegistrado`.

- [ ] **Step 4: Executar teste do modelo e confirmar GREEN**

Run: `flutter test test/sessao_foco_model_test.dart`
Expected: PASS.

- [ ] **Step 5: Escrever testes falhos do repositório**

Usar `SharedPreferences.setMockInitialValues`. Cobrir ausência, round-trip e remoção; JSON inválido deve ser removido e retornar `null`.

- [ ] **Step 6: Implementar `SessaoFocoRepository` e `AppStorageSessaoFocoRepository`**

O repositório não registra histórico e não conversa com Android; responsabilidade limitada ao snapshot Dart.

- [ ] **Step 7: Executar testes da task**

Run: `flutter test test/sessao_foco_model_test.dart test/servicos/sessao_foco_repository_test.dart`
Expected: PASS.

- [ ] **Step 8: Revisar diff sem commit**

Run: `git diff --check -- lib/domain/models/sessao_foco.dart lib/servicos/sessao_foco_repository.dart test/sessao_foco_model_test.dart test/servicos/sessao_foco_repository_test.dart`
Expected: nenhuma saída. Commit somente se usuário autorizar.

---

### Task 2: Máquina de estados e idempotência histórica

**Files:**
- Create: `lib/servicos/sessao_foco_controller.dart`
- Create: `lib/servicos/focus_notification_gateway.dart`
- Test: `test/servicos/sessao_foco_controller_test.dart`

**Interfaces:**
- Consumes: modelo e repositório da Task 1.
- Produces: `abstract interface class FocusNotificationGateway` com `bool get isSupported`, `publish(SessaoFoco)`, `clear()`, `readSnapshot()` e `openDigitalWellbeingSettings()`; testes usam fake deste contrato.
- Produces: `abstract interface class SessaoHistoricoWriter { Future<void> registrar(SessaoFoco sessao); }`.
- Produces: `AppStorageSessaoHistoricoWriter`, convertendo o snapshot em registro de `ct_sessoes` com o mesmo `id`.
- Produces: `SessaoFocoController extends ChangeNotifier` com `inicializar()`, `iniciar(...)`, `pausar()`, `retomar()`, `encerrarESalvar()`, `descartar()`, `sincronizarComAndroid()` e `duracaoEm(DateTime)`.

- [ ] **Step 1: Escrever testes falhos do controller**

Injetar relógio `DateTime Function()`, gerador de ID, repositório, writer e gateway fake. Cobrir ordem persistir/publicar/notificar, pausa, retomada, descarte, falha de persistência e falha de notificação sem perda da sessão.

- [ ] **Step 2: Adicionar testes de reconciliação e idempotência**

Cobrir snapshot mais recente, empate com precedência `encerradaPendente > pausada > executando`, encerramento nativo pendente e duas chamadas de encerramento gerando um único ID histórico.

- [ ] **Step 3: Executar teste e confirmar RED**

Run: `flutter test test/servicos/sessao_foco_controller_test.dart`
Expected: FAIL porque controller e interfaces não existem.

- [ ] **Step 4: Implementar contrato do gateway e controller mínimo**

Definir `FocusNotificationGateway` antes do controller. `iniciar` exige concurso e matéria não vazios. Toda transição grava repositório antes de alterar `ValueNotifier`/notificar listeners. Falha do gateway é exposta em `erroNotificacao`, sem desfazer snapshot válido.

- [ ] **Step 5: Implementar writer histórico idempotente**

Usar `AppStorage.registrarSessaoLocal` e ID da sessão foco. O SQLite já usa `ConflictAlgorithm.replace`; `historicoRegistrado` impede trabalho repetido antes da limpeza.

- [ ] **Step 6: Executar testes da task**

Run: `flutter test test/servicos/sessao_foco_controller_test.dart test/integridade_referencial_test.dart`
Expected: PASS.

- [ ] **Step 7: Revisar diff sem commit**

Run: `git diff --check -- lib/servicos/sessao_foco_controller.dart test/servicos/sessao_foco_controller_test.dart`
Expected: nenhuma saída. Commit somente se usuário autorizar.

---

### Task 3: Gateway Flutter para Android

**Files:**
- Modify: `lib/servicos/focus_notification_gateway.dart`
- Create: `lib/servicos/android_focus_notification_gateway.dart`
- Test: `test/servicos/focus_notification_gateway_test.dart`

**Interfaces:**
- Consumes: `SessaoFoco` da Task 1 e contrato `FocusNotificationGateway` da Task 2.
- Produces: `UnsupportedFocusNotificationGateway`, sem efeitos e com `isSupported == false`.
- Produces: `AndroidFocusNotificationGateway` usando canal `com.cronosedital.app/focus` e métodos `publish`, `clear`, `readSnapshot` e `openDigitalWellbeingSettings`.

- [ ] **Step 1: Escrever testes falhos do gateway**

Usar mock binary messenger. Verificar nomes do canal/métodos, payload JSON exato, `null` sem snapshot, limpeza após JSON inválido e gateway não suportado sem chamadas nativas.

- [ ] **Step 2: Executar teste e confirmar RED**

Run: `flutter test test/servicos/focus_notification_gateway_test.dart`
Expected: FAIL porque gateways não existem.

- [ ] **Step 3: Implementar contrato, gateway nulo e gateway Android**

Selecionar implementação com `defaultTargetPlatform`, sem importar `dart:io`, para manter compilação web.

- [ ] **Step 4: Executar teste e confirmar GREEN**

Run: `flutter test test/servicos/focus_notification_gateway_test.dart`
Expected: PASS.

- [ ] **Step 5: Executar compilação web de controle**

Run: `flutter build web --debug`
Expected: build concluído sem referência Android indisponível.

- [ ] **Step 6: Revisar diff sem commit**

Run: `git diff --check -- lib/servicos/focus_notification_gateway.dart lib/servicos/android_focus_notification_gateway.dart test/servicos/focus_notification_gateway_test.dart`
Expected: nenhuma saída. Commit somente se usuário autorizar.

---

### Task 4: Snapshot, notificação e ações nativas Android

**Files:**
- Create: `android/app/src/main/kotlin/com/cronosedital/app/focus/FocusSessionSnapshot.kt`
- Create: `android/app/src/main/kotlin/com/cronosedital/app/focus/FocusSessionStore.kt`
- Create: `android/app/src/main/kotlin/com/cronosedital/app/focus/FocusNotificationManager.kt`
- Create: `android/app/src/main/kotlin/com/cronosedital/app/focus/FocusActionReceiver.kt`
- Modify: `android/app/src/main/kotlin/com/cronosedital/app/MainActivity.kt`
- Modify: `android/app/src/main/AndroidManifest.xml`
- Modify: `android/app/build.gradle.kts`
- Create: `android/app/src/test/kotlin/com/cronosedital/app/focus/FocusSessionSnapshotTest.kt`
- Create: `test/android_focus_policy_test.dart`

**Interfaces:**
- Consumes: canal e payload da Task 3.
- Produces: `FocusSessionSnapshot.fromJson(String)`, `toJson()`, `pause(now)`, `resume(now)` e `finish(now)`.
- Produces: preferências `cronos_focus_session`, chave `snapshot`.
- Produces: receiver não exportado com ações `FOCUS_PAUSE`, `FOCUS_RESUME`, `FOCUS_FINISH`.
- Produces: canal de notificação `focus_session`, ID fixo `3301`.

- [ ] **Step 1: Configurar JUnit e escrever testes Kotlin falhos**

Adicionar `testImplementation("junit:junit:4.13.2")`. Cobrir round-trip, versão inválida, pausa, retomada, encerramento pendente, repetição idempotente e relógio regressivo.

- [ ] **Step 2: Executar teste Kotlin e confirmar RED**

Run: `android/gradlew -p android :app:testDebugUnitTest --tests '*FocusSessionSnapshotTest'`
Expected: FAIL porque classes nativas não existem.

- [ ] **Step 3: Implementar snapshot e store nativos**

Usar `org.json`. Store remove JSON inválido/versão desconhecida e retorna `null`.

- [ ] **Step 4: Implementar `FocusNotificationManager`**

Criar canal em API 26+. Para `executando`, usar `setUsesChronometer(true)` e base derivada da duração acumulada. Para `pausada`, exibir duração congelada. Usar `setOngoing(true)` e `PendingIntent.FLAG_IMMUTABLE | FLAG_UPDATE_CURRENT`.

- [ ] **Step 5: Implementar `FocusActionReceiver`**

Carregar snapshot, aplicar somente transição válida, persistir antes de atualizar/cancelar notificação. `FOCUS_FINISH` grava `encerradaPendente` e cancela ID `3301`; não acessa SQLite Flutter.

- [ ] **Step 6: Implementar canal em `MainActivity.configureFlutterEngine`**

`publish` valida e persiste antes de publicar; `readSnapshot` retorna mapa ou `null`; `clear` remove snapshot e notificação; `openDigitalWellbeingSettings` tenta `android.settings.WELLBEING_SETTINGS` e usa `Settings.ACTION_SETTINGS` como fallback.

- [ ] **Step 7: Declarar receiver e escrever teste de política Android**

Receiver deve ter `android:exported="false"`. `test/android_focus_policy_test.dart` verifica receiver/canal e ausência literal de todas as permissões proibidas e de `<service` relacionado ao foco.

- [ ] **Step 8: Executar testes nativos e de política**

Run: `android/gradlew -p android :app:testDebugUnitTest --tests '*FocusSessionSnapshotTest' && flutter test test/android_focus_policy_test.dart`
Expected: PASS.

- [ ] **Step 9: Revisar diff sem commit**

Run: `git diff --check -- android/app/src/main android/app/src/test android/app/build.gradle.kts test/android_focus_policy_test.dart`
Expected: nenhuma saída. Commit somente se usuário autorizar.

---

### Task 5: Inicialização, ciclo de vida e recuperação

**Files:**
- Create: `lib/widgets/sessao_foco_host.dart`
- Modify: `lib/main.dart:18-55`
- Test: `test/sessao_foco_host_test.dart`

**Interfaces:**
- Consumes: controller e gateway das Tasks 2 e 3.
- Produces: `SessaoFocoHost`, um `StatefulWidget`/`WidgetsBindingObserver` que inicializa, sincroniza em `resumed` e apresenta recuperação.
- Produces: composição única de dependências criada durante `_inicializarAplicacao()`.

- [ ] **Step 1: Escrever widget tests falhos**

Cobrir sessão ausente, sessão executando com diálogo `Continuar`/`Encerrar e salvar`, sessão pausada restaurada sem contagem e `encerradaPendente` registrada automaticamente uma vez.

- [ ] **Step 2: Adicionar teste de retomada**

Simular `AppLifecycleState.resumed`; garantir uma sincronização por retomada e adoção do snapshot mais recente sem somar duração duas vezes.

- [ ] **Step 3: Executar teste e confirmar RED**

Run: `flutter test test/sessao_foco_host_test.dart`
Expected: FAIL porque host não existe.

- [ ] **Step 4: Implementar host e bootstrap**

Inicializar dependências antes de `runApp`. Envolver conteúdo do `MaterialApp.builder` com `SessaoFocoHost`, preservando `InterstitialAdHost` e `BannerAdHost` existentes.

- [ ] **Step 5: Executar testes da task**

Run: `flutter test test/sessao_foco_host_test.dart test/widget_test.dart test/interstitial_ad_policy_test.dart`
Expected: PASS.

- [ ] **Step 6: Revisar diff sem commit**

Run: `git diff --check -- lib/main.dart lib/widgets/sessao_foco_host.dart test/sessao_foco_host_test.dart`
Expected: nenhuma saída. Commit somente se usuário autorizar.

---

### Task 6: Integrar tela cheia e cronômetro flutuante

**Files:**
- Modify: `lib/cronometro_screen.dart`
- Modify: `lib/cronometro_flutuante.dart`
- Modify: `test/cronometro_acessibilidade_test.dart`
- Create: `test/cronometro_modo_foco_test.dart`

**Interfaces:**
- Consumes: instância única de `SessaoFocoController` da Task 5.
- Produces: toggle `Modo foco`, texto explicativo e link `Configurar bloqueio de apps` somente no Android.
- Produces: tela cheia e overlay lendo estado/duração do mesmo controller.

- [ ] **Step 1: Escrever testes falhos da interface**

Cobrir toggle desligado por padrão, início com opt-in, ausência dos controles Android em plataforma não Android, link do Bem-estar Digital e mensagem quando publicação da notificação falha.

- [ ] **Step 2: Adicionar teste de compartilhamento de estado**

Montar tela e `CronometroFlutuanteWidget` com o mesmo controller fake. Pausar em um deve atualizar estado e semântica no outro sem criar segunda sessão.

- [ ] **Step 3: Executar testes e confirmar RED**

Run: `flutter test test/cronometro_modo_foco_test.dart test/cronometro_acessibilidade_test.dart`
Expected: FAIL porque UI ainda usa motores independentes.

- [ ] **Step 4: Migrar ações de sessão para o controller**

Substituir gravação direta em `_pararESalvar` pelos métodos do controller. Manter seleção, modo livre/Pomodoro e apresentação local; duração estudada e estado ativo vêm do controller.

- [ ] **Step 5: Adicionar controles de modo foco**

Mostrar toggle e link somente quando `gateway.isSupported`. Toggle não persiste como preferência global; vale para próxima sessão.

- [ ] **Step 6: Ligar tela flutuante ao mesmo estado**

Remover criação de sessão paralela. Overlay observa controller e delega pausa, retomada, encerramento e descarte.

- [ ] **Step 7: Executar testes da task**

Run: `flutter test test/cronometro_modo_foco_test.dart test/cronometro_acessibilidade_test.dart test/servicos/sessao_foco_controller_test.dart`
Expected: PASS.

- [ ] **Step 8: Revisar diff sem commit**

Run: `git diff --check -- lib/cronometro_screen.dart lib/cronometro_flutuante.dart test/cronometro_modo_foco_test.dart test/cronometro_acessibilidade_test.dart`
Expected: nenhuma saída. Commit somente se usuário autorizar.

---

### Task 7: Verificação integrada e documentação da issue

**Files:**
- Modify only if required by failures: files from Tasks 1–6
- External update after verification: GitLab issue #33

**Interfaces:**
- Consumes: feature completa.
- Produces: APK debug verificado e evidência dos critérios automatizados.

- [ ] **Step 1: Formatar código**

Run: `dart format lib/domain/models/sessao_foco.dart lib/servicos/sessao_foco_repository.dart lib/servicos/sessao_foco_controller.dart lib/servicos/focus_notification_gateway.dart lib/servicos/android_focus_notification_gateway.dart lib/widgets/sessao_foco_host.dart lib/main.dart lib/cronometro_screen.dart lib/cronometro_flutuante.dart test/sessao_foco_model_test.dart test/servicos/sessao_foco_repository_test.dart test/servicos/sessao_foco_controller_test.dart test/servicos/focus_notification_gateway_test.dart test/sessao_foco_host_test.dart test/cronometro_modo_foco_test.dart test/android_focus_policy_test.dart`
Expected: arquivos formatados sem erro.

- [ ] **Step 2: Executar suíte Flutter completa**

Run: `flutter test`
Expected: todos os testes passam.

- [ ] **Step 3: Executar análise estática**

Run: `flutter analyze`
Expected: `No issues found!`.

- [ ] **Step 4: Executar testes Android**

Run: `android/gradlew -p android :app:testDebugUnitTest --stacktrace`
Expected: `BUILD SUCCESSFUL`.

- [ ] **Step 5: Gerar APK debug**

Run: `flutter build apk --debug`
Expected: APK criado em `build/app/outputs/flutter-apk/app-debug.apk`.

- [ ] **Step 6: Auditar manifesto final**

Run: `flutter test test/android_focus_policy_test.dart test/android_manifest_internet_permission_test.dart test/android_security_config_test.dart`
Expected: PASS e nenhuma permissão proibida.

- [ ] **Step 7: Testar em dispositivo Android quando disponível**

Validar: iniciar com modo foco, swipe dos recentes, pausar/retomar/encerrar pela notificação, reabrir, deduplicar histórico e reiniciar aparelho sem recriação automática da notificação.

- [ ] **Step 8: Revisar alterações finais**

Run: `git status --short && git diff --check`
Expected: somente arquivos planejados, spec e plano; nenhuma mudança local preexistente alterada.

- [ ] **Step 9: Atualizar issue #33 após todos os checks**

Marcar somente critérios realmente verificados. Registrar comandos e resultado do teste em dispositivo. Ler issue novamente para confirmar atualização.

- [ ] **Step 10: Não criar commit sem autorização**

Se usuário autorizar, agrupar commits por tasks com mensagens convencionais. Caso contrário, entregar árvore de trabalho verificada sem commit.
