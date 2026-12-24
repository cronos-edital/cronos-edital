import 'reminder_scheduler.dart';

/// Fora da web esta função nunca é chamada (ver `criarReminderScheduler`).
ReminderScheduler criarReminderSchedulerWeb() =>
    const ReminderSchedulerIndisponivel();
