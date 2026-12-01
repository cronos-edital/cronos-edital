# Issue #43 — segurança e persistência Web

> Documento histórico. Desde a #50 o app aceita somente a origem própria (`api.tapiocageek.com.br`).

## Escopo

A versão Web passa a ser tratada como uma plataforma suportada somente quando o host publicar os artefatos com HTTPS e aplicar os headers definidos em `web/_headers`.

## Correções

- `sqflite_common_ffi_web` foi adicionado para fornecer SQLite compilado para WebAssembly, persistido no IndexedDB.
- `DatabaseHelper` seleciona `databaseFactoryFfiWeb` exclusivamente quando `kIsWeb`; Android e demais plataformas continuam usando o factory padrão do `sqflite`.
- A versão Web não tenta usar identificadores de hardware. O licenciamento usa um identificador aleatório de instalação persistido no armazenamento local do navegador e deriva dele um hash exibível.
- `web/index.html` inclui uma CSP de fallback para hosts que não aceitam configuração de headers.
- `web/_headers` define CSP, HSTS, `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy` e `Permissions-Policy` para hosts compatíveis com o formato Netlify.

## Limitações conhecidas

- O identificador Web é vinculado ao perfil/origem do navegador. Limpar dados do site, usar outro navegador, trocar a origem ou usar navegação privada pode gerar outro identificador e exigir nova licença.
- IndexedDB é armazenamento local do navegador; não é sincronização entre dispositivos nem backup remoto.
- O `sqflite_common_ffi_web` ainda é experimental. O deploy deve manter os arquivos `sqlite3.wasm` e `sqflite_sw.js` gerados em `web/`.
- A CSP meta é apenas fallback. Em produção, o host deve enviar os headers HTTP de `web/_headers`; meta tags não substituem HSTS, `X-Frame-Options` ou `Permissions-Policy`.
- `Strict-Transport-Security` só deve ser enviado por HTTPS. Não usar a configuração de produção em servidor HTTP local.

## Publicação

```bash
flutter pub get
dart run sqflite_common_ffi_web:setup --force
flutter build web --release
```

Publicar o conteúdo de `build/web/` em um host HTTPS que preserve `_headers` e os binários WASM. Se o provedor não suportar `_headers`, reproduzir os mesmos headers na configuração nativa do provedor antes de liberar o endereço aos usuários.

## Verificações realizadas

- `flutter build web --release --no-pub` antes da mudança: compilação existente confirmada.
- O setup do SQLite Web gerou `web/sqlite3.wasm` e `web/sqflite_sw.js`.
- A validação final deve incluir `flutter analyze`, `flutter test`, `flutter build web --release` e `git diff --check`.

## Verificação de publicação local

Em 2026-10-01, `flutter test test/web_security_config_test.dart`, `flutter analyze` e `flutter build web --release` concluíram com sucesso. O conteúdo produzido em `build/web/` respondeu localmente para `index.html`, `sqlite3.wasm`, `sqflite_sw.js` e `_headers`; o Chrome headless carregou o documento compilado sem falha de carregamento.

O endpoint remoto usado pelo catálogo Premium, `<repositorio-de-terceiro>`, respondeu `200` à requisição de origem cruzada e publicou `Access-Control-Allow-Origin: *`. Esta confirmação vale para a publicação consultada nessa data; qualquer troca de host ou endpoint exige nova validação de CORS antes do deploy.

