# Migração dos plugins Android para Built-in Kotlin

## Problema

O Flutter 3.47.2 exibia um aviso durante o build porque `device_info_plus`, `file_picker` e `package_info_plus` ainda usavam o Kotlin Gradle Plugin tradicional.

O aviso não interrompia o build atual, mas futuras versões do Flutter poderão rejeitar esses plugins.

## Correção

Dependências atualizadas para versões compatíveis com a migração Android atual:

- `device_info_plus`: `^13.2.0`
- `file_picker`: `^13.1.0`
- `package_info_plus`: `^10.2.1`

As três versões exigem Flutter 3.38.0 ou superior. O projeto usa Flutter 3.47.2.

O Flutter mantém as propriedades de compatibilidade do template em
`android/gradle.properties`. A correção depende das versões atualizadas dos
plugins, que não acionam mais o aviso de uso incompatível do Kotlin Gradle Plugin.

Nenhum código de aplicação foi alterado. As APIs utilizadas pelo projeto permanecem compatíveis:

- `DeviceInfoPlugin()`
- `PackageInfo.fromPlatform()`
- `FilePicker.platform.pickFiles(...)`

## Rollback

Para reverter a migração, restaure as versões anteriores no `pubspec.yaml`:

- `device_info_plus: ^11.0.0`
- `file_picker: ^10.3.10`
- `package_info_plus: ^8.0.0`

Depois execute `flutter pub get`.

## Verificação

Executar no diretório raiz do projeto:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
flutter build apk --release
```

O resultado esperado é ausência do aviso sobre plugins que aplicam Kotlin Gradle
Plugin e geração dos APKs debug e release com sucesso.
