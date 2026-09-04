# Tracker Editais

Aplicativo de gestão de concursos, estudos e acompanhamento de desempenho.

## Visão geral

- acompanhamento de editais e matérias;
- controle de progresso e desempenho;
- experiência mobile moderna e profissional;
- arquitetura offline-first com sincronização local.

## Stack

- Flutter
- Dart
- SQLite local
- SharedPreferences

## Build

```bash
flutter pub get
flutter test
flutter build apk --release
```

### Assinatura Android

O release exige uma chave própria e nunca usa a chave de debug. Copie
`android/key.properties.example` para `android/key.properties`, ajuste os
valores e mantenha o arquivo fora do Git. O keystore também deve ficar fora do
repositório.

### Licenças

O gerador externo precisa assinar um payload JSON com estes campos obrigatórios:

```json
{
	"version": 2,
	"product": "tracker_editais",
	"keyId": "primary-2026",
	"deviceHash": "HASH_DO_DISPOSITIVO",
	"validoAte": null
}
```

O payload completo é assinado com a chave privada fora do aplicativo. A chave
pública pode ser distribuída no APK; ela não é um segredo.
# app_concursos
