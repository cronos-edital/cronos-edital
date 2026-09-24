# Regras mínimas para a aplicação Flutter.
# O embedding e o registrador de plugins são descobertos por reflexão no Android.
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.cronosedital.app.MainActivity { *; }

# O embedding do Flutter contém suporte opcional a deferred components da Play Store.
# O Cronos Edital não usa deferred components, portanto essas classes opcionais do
# Play Core não fazem parte do APK e podem ser ignoradas pelo R8 com segurança.
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
