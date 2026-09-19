# Issue #37 — Dependências e Built-in Kotlin

## Escopo aplicado

- Atualização de `sqflite` para `2.4.4`.
- Atualização de `sqflite_common_ffi` para `2.4.3`.
- Atualização de `archive` para `4.3.0`.
- Atualização de `open_file` para `4.0.0`; a API usada por `TelaBiblioteca` e `TelaMateria` permanece compatível.
- Remoção das flags legadas `android.newDsl` e `android.builtInKotlin`.
- Remoção do registro do plugin externo `org.jetbrains.kotlin.android`.
- Permanência da configuração `kotlin { compilerOptions { jvmTarget = JVM_17 } }`, suportada pela configuração Built-in Kotlin.

`device_info_plus`, `file_picker` e `package_info_plus` não foram atualizados novamente porque já estavam na versão prevista pela migração anterior. O fluxo de fingerprint/licenciamento não foi alterado.

## Plataforma

O produto mantém escopo Android-only. Não foi adicionada validação iOS.

## Validação

- `flutter analyze --fatal-warnings --fatal-infos`: aprovado.
- `flutter test`: 82 testes aprovados.
- `git diff --check`: aprovado.
- `./gradlew :app:tasks --warning-mode=all --no-daemon`: bloqueado neste ambiente pelo Flutter Gradle Plugin instalado, que falha ao configurar AGP 9 com `ApplicationExtension`/`AbstractAppExtension`. O bloqueio é ambiental/toolchain e não foi contornado com alteração funcional no app.

A validação completa do Gradle/Android release deve ser repetida em um ambiente Flutter compatível com AGP 9 antes da publicação do artefato Android.