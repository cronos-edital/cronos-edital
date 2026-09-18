# Regras mínimas para a aplicação Flutter.
# O embedding e o registrador de plugins são descobertos por reflexão no Android.
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.trackereditais.app.MainActivity { *; }
