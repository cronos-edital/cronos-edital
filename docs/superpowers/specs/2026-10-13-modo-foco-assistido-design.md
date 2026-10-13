# Modo foco assistido — design

## Contexto

A issue #33 propunha bloquear aplicativos distrativos durante sessões de estudo. A pesquisa técnica registrada na issue #39 concluiu que um bloqueio rígido exigiria APIs e permissões de alto risco, como `AccessibilityService`, `SYSTEM_ALERT_WINDOW` ou acesso amplo a pacotes instalados.

O escopo foi alterado para um modo foco assistido. O recurso preserva a sessão, mantém controles em uma notificação Android e orienta o usuário a configurar o Bem-estar Digital quando desejar bloqueio externo. O recurso não observa nem controla outros aplicativos.

## Objetivos

- Manter uma sessão ativa ao trocar de aplicativo ou remover o Cronos Edital da tela de recentes.
- Recuperar com segurança uma sessão após recriação da interface ou processo Flutter.
- Oferecer controles Android para abrir, pausar, retomar e encerrar a sessão.
- Centralizar máquina de estados e persistência usadas pelas interfaces de cronômetro no Android.
- Funcionar sem servidor e sem permissões de acesso a outros aplicativos ou ao dispositivo.
- Registrar a sessão histórica uma única vez, mesmo após falhas ou recuperação.

## Fora do escopo

- Bloquear, fechar, ocultar ou monitorar outros aplicativos.
- Usar `AccessibilityService`, `DeviceAdminReceiver`, `SYSTEM_ALERT_WINDOW`, `QUERY_ALL_PACKAGES` ou histórico de uso.
- Restaurar automaticamente a notificação após reinício do aparelho.
- Adicionar comportamento equivalente de notificação persistente em iOS, web ou desktop.
- Refatorar armazenamento ou telas não relacionadas ao cronômetro.

## Comportamento aprovado

- O modo foco assistido e sua persistência são exclusivos do Android.
- Cronômetros em iOS, web e desktop permanecem inalterados.
- Remover o aplicativo da tela de recentes não encerra a sessão.
- Reiniciar o aparelho mantém o estado salvo, mas não recria a notificação automaticamente.
- Na primeira abertura após reinício ou interrupção, o usuário escolhe continuar ou encerrar e salvar.
- O modo foco é opt-in por sessão e permanece desligado por padrão.

## Arquitetura

### `SessaoFoco`

Modelo imutável com:

- ID estável da sessão;
- concurso e matéria, com IDs e nomes;
- tópico opcional;
- estado `executando`, `pausada` ou `encerradaPendente`;
- instante de início;
- duração acumulada antes da última retomada;
- instante da última retomada, quando em execução;
- instante e origem da última transição;
- flag que indica modo foco ativo;
- flag que indica se a sessão histórica já foi registrada.

A duração é calculada por timestamps. Um `Timer.periodic` pode atualizar somente a apresentação; nunca será fonte de verdade.

### `SessaoFocoController`

Máquina de estados com as operações:

- `iniciar`;
- `pausar`;
- `retomar`;
- `encerrarESalvar`;
- `descartar`;
- `recuperar`;
- `sincronizarComAndroid`.

Cada transição persiste o novo snapshot antes de notificar a interface ou atualizar a notificação Android. O controller expõe estado observável para tela cheia e cronômetro flutuante, eliminando motores de sessão independentes.

### `SessaoFocoRepository`

Contrato para ler, gravar e remover o snapshot ativo. A implementação usa `AppStorage`, mas o fluxo de modo foco só cria e recupera snapshots no Android.

No Android, o snapshot necessário às ações nativas também é espelhado em `SharedPreferences` do aplicativo por meio do canal nativo. O snapshot contém versão de esquema e `updatedAt`. Na reconciliação, vence o snapshot válido com transição mais recente.

### `FocusNotificationGateway`

Contrato para:

- detectar suporte Android;
- publicar ou atualizar notificação;
- removê-la;
- obter o snapshot Android mais recente;
- receber eventos de ação nativa.

A implementação Android usa `MethodChannel` e uma chamada de sincronização na inicialização ou retomada. Fora do Android, o gateway não produz efeitos e o modo foco não aparece.

### Integração Android

A implementação usa:

- `NotificationManager`;
- notificação ongoing com cronômetro nativo;
- `BroadcastReceiver` para pausar, retomar e encerrar;
- `PendingIntent` explícito para abrir `MainActivity`;
- armazenamento nativo do snapshot mínimo.

Não haverá `ForegroundService`. O cronômetro visual da notificação usa a base temporal do Android e não requer atualização por segundo. O receiver processa somente ações explícitas do usuário.

## Fluxos

### Iniciar

1. Validar concurso e matéria.
2. Criar ID estável e snapshot em execução.
3. Persistir snapshot Dart.
4. Se modo foco estiver ativo no Android, persistir snapshot nativo e publicar notificação.
5. Atualizar interface.

Falha na notificação não cancela a sessão. A interface informa que os controles Android estão indisponíveis.

### Pausar e retomar

A transição pode nascer na interface Flutter ou no receiver Android.

- A origem grava duração acumulada, estado, timestamp e `updatedAt`.
- A notificação é atualizada depois da gravação.
- Ao voltar ao app, o controller busca o snapshot nativo e reconcilia pela transição mais recente.

### Encerrar e salvar

1. Calcular duração final a partir do snapshot.
2. Marcar encerramento com o mesmo ID estável.
3. Registrar a sessão histórica se o ID ainda não estiver registrado.
4. Marcar o registro como concluído.
5. Remover snapshot ativo e notificação.

O histórico deve impor idempotência pelo ID da sessão. Repetir uma ação após crash não cria sessão duplicada.

### Recuperar

- Snapshot em execução: oferecer `Continuar` ou `Encerrar e salvar`.
- Snapshot pausado: restaurar pausado sem iniciar contagem.
- Snapshot encerrado pelo Android: registrar no histórico uma única vez e limpar estado transitório.
- Snapshot inválido, incompatível ou incompleto: remover estado transitório e notificação; não criar histórico.
- Snapshot nativo mais recente: adotá-lo e atualizar persistência Dart.
- Snapshot Dart mais recente: enviá-lo ao Android antes de atualizar a notificação.

### Reinício do aparelho

Nenhum receiver de boot será declarado. O snapshot continua persistido. Ao abrir o aplicativo, o fluxo de recuperação oferece continuar ou encerrar e salvar.

## Interface

### Tela do cronômetro

- Toggle `Modo foco`, desligado por padrão.
- Texto: `Mantém a sessão ativa e mostra controles na notificação.`
- Explicação de que o Cronos Edital não bloqueia outros aplicativos e que bloqueio externo depende do Bem-estar Digital do aparelho.

Em plataformas não Android, controles e textos do modo foco ficam ocultos. O cronômetro existente permanece inalterado.

### Notificação Android

Conteúdo:

- título `Sessão de estudo`;
- nome da matéria;
- cronômetro nativo enquanto executando;
- duração congelada enquanto pausada;
- ações `Pausar` ou `Retomar`, `Encerrar` e `Abrir`.

A notificação é ongoing durante sessão ativa. A ação `Encerrar` remove a notificação depois de persistir o encerramento. O aplicativo conclui o registro histórico ao abrir, caso o receiver não possa acessar o banco Flutter.

### Recuperação

Após detectar sessão interrompida, mostrar diálogo com:

- matéria;
- duração calculada;
- `Continuar`;
- `Encerrar e salvar`.

O diálogo não usa linguagem punitiva e não presume distração.

## Erros e integridade

- Persistência falhou: não confirmar transição na interface.
- Notificação falhou: preservar sessão e informar limitação.
- Ação nativa repetida: ignorar quando estado alvo já estiver aplicado.
- Encerramento repetido: deduplicar pelo ID estável.
- Snapshot corrompido: limpar somente estado transitório, registrar erro tratado e preservar histórico existente.
- Divergência Dart/Android: validar versão e escolher maior `updatedAt`; em empate, preferir estado encerrado ou pausado ao estado executando.
- Relógio do sistema alterado: duração acumulada nunca pode diminuir; valores negativos são limitados a zero. A notificação usa tempo monotônico enquanto viva, e a recuperação usa timestamps persistidos.

## Segurança e privacidade

Android 13 ou superior exige `POST_NOTIFICATIONS` para exibir a notificação. O app solicita essa permissão somente quando o usuário ativa o modo foco. Se o usuário negar, a sessão continua no app e a interface informa que os controles externos não estão disponíveis.

O recurso não solicita nem adiciona:

- `PACKAGE_USAGE_STATS`;
- `BIND_ACCESSIBILITY_SERVICE`;
- `SYSTEM_ALERT_WINDOW`;
- `QUERY_ALL_PACKAGES`;
- `RECEIVE_BOOT_COMPLETED`;
- permissões de administrador do dispositivo.

O app não coleta lista de aplicativos, eventos de uso ou conteúdo de outras janelas.

## Arquivos previstos

Dart:

- `lib/domain/models/sessao_foco.dart`;
- `lib/servicos/sessao_foco_controller.dart`;
- `lib/servicos/sessao_foco_repository.dart`;
- `lib/servicos/focus_notification_gateway.dart`;
- implementações condicionais do gateway;
- `lib/cronometro_screen.dart`;
- `lib/cronometro_flutuante.dart`;
- `lib/main.dart`.

Android:

- `android/app/src/main/kotlin/com/cronosedital/app/MainActivity.kt`;
- novo receiver de ações;
- utilitário de snapshot/notificação;
- `android/app/src/main/AndroidManifest.xml`;
- recursos Android necessários ao canal e às ações.

Testes:

- unidade para modelo, cálculo e máquina de estados;
- unidade para repositório e reconciliação;
- widget para toggle e recuperação;
- Kotlin para serialização, transições do receiver e intents da notificação;
- teste manual em dispositivo para swipe, ações e reabertura.

## Critérios de verificação

- `flutter test` passa.
- `flutter analyze` passa.
- testes Android passam via Gradle.
- `flutter build apk --debug` conclui.
- Manifesto final não contém permissões sensíveis proibidas.
- Em dispositivo Android, sessão continua após swipe dos recentes.
- Pausar, retomar e encerrar pela notificação reconciliam corretamente ao reabrir.
- Reinício do aparelho não recria notificação e oferece recuperação na próxima abertura.
- Uma sessão encerrada gera no máximo um registro histórico.
