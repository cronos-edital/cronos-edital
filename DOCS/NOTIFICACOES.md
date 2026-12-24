# Lembretes locais (notificações)

Issues: #65 (Android), #66 (preferências), #67 (web/PWA).

## Princípios

- Tudo é calculado no aparelho. Nenhum servidor, nenhum push remoto,
  nenhuma permissão de rede.
- Desligado por padrão. A permissão `POST_NOTIFICATIONS` (Android 13+) ou a
  permissão do navegador só é pedida quando o usuário liga "Ativar
  lembretes" em Notificações.

## Arquitetura

- `lib/servicos/notificacoes/lembrete.dart`: modelo `Lembrete`, tipos e
  `PreferenciasLembretes` (chave `lembretes_prefs_v1`).
- `lib/servicos/notificacoes/planejador_lembretes.dart`: função pura
  `planejarLembretes()` que usa a mesma agregação da Agenda
  (`montarAgenda`) e gera os lembretes dos próximos 14 dias (máx. 60),
  com ids estáveis (FNV-1a) e respeitando a janela de silêncio.
- `lib/servicos/notificacoes/reminder_scheduler.dart`: interface
  `ReminderScheduler` + implementações Android (canal
  `com.cronosedital.app/reminders`), web e "indisponível".
- `lib/servicos/notificacoes/lembretes_service.dart`: replaneja ao abrir o
  app, ao voltar para ele (`AppLifecycleState.resumed`), quando eventos
  mudam (`AgendaService.alteracoes`) e quando as preferências mudam.

## Android

`android/app/src/main/kotlin/com/cronosedital/app/reminders/`:

- `ReminderScheduler.kt`: `AlarmManager.setAndAllowWhileIdle` (inexato).
  Não usa `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`; o sistema pode atrasar
  alguns minutos.
- `ReminderStore.kt`: guarda a agenda em SharedPreferences nativas.
- `ReminderReceiver.kt`: mostra a notificação (canal `study_reminders`) e,
  em `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `TIME_SET` e
  `TIMEZONE_CHANGED`, reagenda o que estava salvo.

`RECEIVE_BOOT_COMPLETED` foi adicionada só para esse receiver (privado,
`exported="false"`). O teste `test/android_focus_policy_test.dart` garante
que ela só aparece nesse intent-filter e que não há alarmes exatos.

## Web/PWA

`reminder_scheduler_web.dart` usa a Notification API (via service worker
quando há um registrado). Limitações, também mostradas na tela:

- só dispara com o app aberto (aba ou PWA instalado);
- ao abrir, mostra os lembretes de hoje que já passaram e não foram vistos
  (controle em `localStorage`, chave `cronos_lembretes_disparados`);
- sem push com o app fechado: exigiria servidor de push, que o projeto não
  usa. No iOS, notificações web exigem o PWA instalado (iOS 16.4+).

## Desktop

Ainda sem lembretes; a tela informa e sugere a exportação `.ics`.
