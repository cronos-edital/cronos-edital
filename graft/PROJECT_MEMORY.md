# Project memory

## Free/Premium access

- The app opens as Free. `PremiumGate` is in-memory only; a persisted boolean never authorizes Premium.
- Free users are limited to three editais and see ads. Premium removes that limit and ads react to `premiumNotifier`.
- `SubscriptionService` exposes Google Play products `premium_monthly` and `premium_yearly`, drives product loading, purchases and restoration, and completes pending transactions.
- Google Play client checks are not authoritative server validation. A confirmed purchase directs the user to activate the device license instead of directly granting Premium.
- `OfflineLicenseService` verifies an Ed25519-signed token bound to a random per-installation code, with only `premium_monthly` or `premium_yearly` products and a future expiry. It is the current Premium authority. It has no online revocation and expiry relies on the device clock.
- The Flutter subscriber login exchanges e-mail/password with `https://cronoseditais.vercel.app/api/login`, extracts the `sessao` cookie, then fetches `/api/minha-licenca` and activates only the returned Ed25519 token. Session values are Base64URL and may end in `=`; parse the cookie at its first `=` or the app discards valid sessions. `test/assinante_service_test.dart` protects this flow.
- Legacy `LicencaService`, fingerprint and `ct_licenca_*` state were retired. `LegacyLicenseCleanup` removes only those old keys; the signed offline token is a separate mechanism.

## Paywall and issue #6

- `PaywallSheet` is available from the Free plan badge and the edital-limit gate. It presents monthly and annual plans, defaults to annual, labels it “Melhor valor”, shows returned store prices, supports restoration and opens offline activation.
- The sheet closes only when `PremiumGate` changes to Premium, not when the purchase request merely starts.
- Unit coverage: `test/paywall_sheet_test.dart` covers plan IDs, benefits, purchase flow and entry point. `test/subscription_service_test.dart` covers allowed IDs and trusted Play purchase shape.
- The remaining acceptance task for GitLab issue #6 is a real Google Play Internal Testing transaction. It requires a release uploaded to the Play Console, active products with the exact IDs above, and a licensed tester account/device; this repository cannot perform that external transaction without those resources.
- On 2026-10-01, `flutter build apk --debug` completed successfully for this flow. Android device `23049PCD8G` (Android 15) is now ADB-authorized and has `com.cronosedital.app` version 1.0.13 (versionCode 34) installed. The locally built debug APK is version 1.0.3 (versionCode 4), debug-signed, and must not replace the installed Play build: it is a downgrade and not the Internal Testing artifact. A real purchase validation must use the existing/newer Play-distributed Internal Testing build and an authorized tester account.
- The matching release APK at `build/app/outputs/flutter-apk/app-release.apk` was inspected and installed with `adb install -r`: package `com.cronosedital.app`, version 1.0.13 (versionCode 34), signed by `CN=Cronos Edital Upload`. Its SHA-256 was identical to the previously installed APK, so this preserved the app data and did not change the executable under test.

## Offline activation code and issue #15

- New installations generate and persist a neutral 22-character uppercase Base64URL device code; it never has the legacy `CRONOS-` prefix.
- Existing persisted codes, including `CRONOS-` values, remain unchanged so signed licenses bound to them continue to activate Premium.
- `test/offline_license_test.dart` covers generation, stable persistence, signed activation and legacy-code migration.

## License issuer and issue #16

- `tool/licenciadora/` is the license issuer: HTTP server, SQLite store and web panel for signing Ed25519 license tokens. It is a standalone Dart package with its own `pubspec.yaml`, so the app build ignores it and `flutter analyze`/`flutter test` do not cover it. Run `dart analyze` and `dart test` inside that folder.
- The Ed25519 private key lives only outside the repository, in a local `.env` (gitignored) or a deployment secret. Its public counterpart must match `publicKeyBase64` in `lib/servicos/offline_license.dart`; a mismatch makes every issued license fail verification.
- The issuer payload contract is exactly `deviceCode`, `expiresAt` and `products`, mirroring `OfflineLicenseVerifier.verify()`. The earlier generator emitted `deviceHash`/`validoAte` and demanded a UUID device code, so no license it produced could activate Premium.
- Device codes are `^[A-Z0-9_-]{22}$`. A null validity now falls back to 365 days instead of emitting a token the app rejects for lack of expiry. Plan days map to `premium_monthly` below 365 and `premium_yearly` at 365 or more.
- `tool/licenciadora/test/licenca_generator_test.dart` replicates the app verifier rules, because `offline_license.dart` cannot be imported there (it depends on Flutter). Update it whenever the verifier changes.

## Operational access separation and issue #19

- Final architecture (superseded the earlier two-project/SSO design): one Vercel project `licenciadora` at `https://cronoseditais.vercel.app` serves catalog, file proxies, subscriber licensing and the admin panel. Extra projects were deleted on 2026-10-03.
- Vercel SSO Protection cannot be used on that project: it applies per project and would block `POST /api/login`, `GET /api/minha-licenca`, `/catalog.json` and the files the app fetches.
- The runtime boundary is `SERVICE_MODE=public|admin|combined`; production runs `combined`, so the Ed25519 signing key lives in the same process as the public catalog. Authorization is by session role: subscriber routes accept `USUARIO`, admin routes accept `ADMIN`, unknown `/api/**` is denied.
- `tool/licenciadora/lib/configuracao_servico.dart` and `lib/politica_rotas.dart` are the config and route policy; `test/adminlte_assets_test.dart` guards that the panel loads only local assets.
- Approved target architecture (not yet implemented): Vercel will run only `SERVICE_MODE=public` against the existing Neon PostgreSQL, without the admin interface or Ed25519 private key. A Docker Compose deployment at `/home/henrique/GIT/licenciadora-admin` will run `SERVICE_MODE=admin` on loopback, connect to that same Neon database by TLS, and hold the signing key locally. The design is `docs/superpowers/specs/2026-10-04-licenciadora-admin-local-design.md`.
- The panel uses locally vendored AdminLTE 4.10.0 and Bootstrap 5.3.8 in `web/vendor/` (`dist/` minified, no source maps), not a CDN, so `script-src 'self'` stays valid. The CSP is now `default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; frame-ancestors 'none'`, and the Google Fonts `@import` was removed.
- The server serves `/vendor/**` from `web/`; without that, the premium-edital proxy would forward those paths upstream.

## Subscription configuration and issue #7

- The client configuration is present: `in_app_purchase` and `in_app_purchase_android` are direct dependencies, and `SubscriptionService` uses the exact product IDs `premium_monthly` and `premium_yearly`.
- Purchase processing accepts only a current Google Play purchase for `com.cronosedital.app`, the requested product, Billing Client purchased state, and nonempty token and signature. It completes pending purchases but does not make the client-side result the Premium authority.
- The unresolved portion is Play Console configuration: both subscriptions need active products, base plans/offers and prices. Validation also needs an authorized Internal Testing account to perform purchase, restoration, cancellation and expiry. This session has an authorized device but no Play Console access or explicit authorization to create a charge.
- Issue #7 is explicitly tracked as a future correction until the Play Console and authorized tester prerequisites are available; it must not be closed from client-only checks.

## Web security and issue #10

- `flutter build web --release` produces `build/web/` with `index.html`, `sqlite3.wasm`, `sqflite_sw.js` and `_headers`; a local HTTP smoke check returned 200 for all four and Chrome headless loaded the compiled HTML.
- The raw GitHub Premium catalog endpoint responded with `Access-Control-Allow-Origin: *` to an Origin request on 2026-10-01. Revalidate this published CORS contract whenever the catalog host changes.
- On 2026-10-02 the published `catalog.json` was re-verified: 200, 97.756 bytes, `text/plain; charset=utf-8`, `cache-control: max-age=300`, envelope absent (top-level keys are only `atualizadoEm` and `editais`), 112 editais with 12 fields, no per-edital `sha256`/`tamanhoBytes`, all 112 file URLs relative, 11.298.092 bytes of edital files. GitHub Pages is not enabled (`michel-softwares.github.io/Editais-Premium/catalog.json` returns 404).
- The `ETag` of that endpoint is not the SHA-256 of the body: header `e3ae54b340c64986335c5307836e6318663fa9aeffea94b30537ef9a44021502` versus body SHA-256 `5de6b9e3adc2a338af9bb16d9ad1cdc9f618df4e1fe78125ebc10c88c2bdc6f7`. Treat it as opaque, useful only for conditional revalidation.
- Canonical payload with real `sha256`/`tamanhoBytes` measures 94.314 bytes, SHA-256 `0c1e569e02206ec5f207804b197eb3f3002c214ec017bbfedb04e92cc84a6bc3`; app limit is 2 MiB.

## Signed premium catalog and issue #17

- Issue #17 owns the signed-catalog publisher work that used to be the P3 item of #16. Documented in `DOCS/ISSUE_17_CATALOGO_PUBLISHER_PAGES.md`; no implementation exists yet.
- Decision: the signed catalog endpoint stays on `raw.githubusercontent.com`. GitHub Pages is for catalog documentation only, Cloudflare Pages is out. `michel-softwares.github.io` is a user domain serving any repo of that user, which widens the origin surface beyond `raw.githubusercontent.com` plus the repository/branch pin.
- `CatalogoPremiumSecurity._origemPermitida` accepts only absolute URLs under `raw.githubusercontent.com/michel-softwares/Editais-Premium/`, or relative URLs. Switching hosts is a security change in the app, not configuration.
- Legacy catalog defects measured on the published file: 9 editais with empty `titulo`/`orgao` and a decorative-line residue in `banca`, all with `ano: 2026` while 7 describe 2022 editais, `cargo` filled with the ficha-informativa label, 103 of 112 sharing one generic `descricao`, 7 with `banca: "A definir"`. Causes are in the publisher parser (exact-string premium marker missing `CONCURSOS`; two `.txt` per TJPI folder picked by `readdir` order).
- Publisher pipeline today is `build-catalog.yml` running `node scripts/build-catalog.mjs . catalog.json` plus an auto-commit. It computes no hash, no size, no signature, and no private key is in the repository.

## Internationalization and issue #11

- Flutter localization is configured through `l10n.yaml`, using `lib/l10n/app_pt.arb` as the Portuguese fallback and `app_pt_BR.arb` for Brazil. Generated `AppLocalizations` is enabled with `flutter: generate: true` and registered in `CronosEditalApp`.
- The application is explicitly set to `pt_BR`. Use `AppLocalizations` for user-facing messages; `AppFormat` centralizes date and number formatting with the same locale.
- The Free-plan usage label on `TelaInicialMobile` now uses the plural-aware `freeEditalUsage(used, limit)` message. Add subsequent strings to the ARB catalog rather than embedding text in widgets.
- Regression coverage: `test/localization_config_test.dart` validates generator configuration, delegate registration, plural support, and the Brazilian formatting helper. The Free-plan UI source test protects the localized counter.

## CI quality formatter

- GitLab `quality` uses `henrique/flutter-android-ci:3.44.9-android-sdk` (Dart 3.12.2). Before publishing Dart changes, run that exact image with `dart format --output=none --set-exit-if-changed` on every changed Dart file; host Dart 3.13.4 can produce a different layout.
- On 2026-10-01, the resulting quality job passed for commit `15bc1052` after applying the CI formatter output. Avoid source-text assertions tied to a particular line wrapping; assert stable substrings instead.
- On 2026-10-01, the Docker host running `gitlab-runner` had neither the base image nor `henrique/flutter-android-ci:3.44.9-android-sdk`; the runner has no Docker Hub credential configuration. Rebuild the base tag from `gitlab-migration-app_concursos/ci-image/Dockerfile`, then build `ci/android/Dockerfile` with the required `3.44.9-android-sdk` tag. The runner uses the host Docker socket and `pull_policy = "if-not-present"`, so the local extended image is sufficient; pipeline 51 job 340 verified this by reporting `Using locally found image version` and succeeding.

## Android tooling and issue #12

- The validated toolchain remains AGP 8.11.1, Gradle 8.14.5, Kotlin 2.2.20 and JDK 21. `flutter test test/android_build_tooling_test.dart` and an Android debug build passed with that combination.
- An isolated AGP 9.1.0 / Gradle 9.3.1 / Kotlin 2.4.0 Built-in Kotlin migration was tested on 2026-10-01. Removing the legacy Kotlin Gradle Plugin and migration flags caused `dev.flutter.flutter-gradle-plugin` to fail with `ApplicationExtensionImpl cannot be cast to AbstractAppExtension` under Flutter 3.47.5. The exploratory edits were reverted; do not publish AGP 9 or Built-in Kotlin changes until Flutter's Android plugin supports that AGP API combination.
- `device_info_plus` 13.3.0 and `package_info_plus` 10.2.2 are current resolvable direct dependencies. The full test suite, static analysis and debug APK build passed on 2026-10-01. Flutter 3.47.5 warns that AGP 8.11.1, Gradle 8.14.5 and Kotlin 2.2.20 will soon be unsupported, but the verified AGP 9/Built-in Kotlin migration remains blocked by the Flutter Gradle plugin incompatibility above.

## Graft maintenance

- `graft/` is an untracked repository map. Update its cards and this file whenever Premium architecture or the relevant tests change.
- The local `graft` CLI is not installed in this shell. Until it is available, maintain the affected cards manually from source and tests, including exact line spans.

## Performance and issue #13

- Dashboard aggregation in `TelaInicialController.carregarDadosCompletos` is linear: it builds lookup maps for matérias, tópicos, sessões and questões before mapping concursos. Avoid reintroducing nested per-concurso filters over the whole collections.
- Domain collections are stored in SQLite `domain_records`; `(collection, position)` is indexed for deterministic filtered reads. `DatabaseHelper.lerPaginaColecaoDominios` and `DomainRepository.listarPagina` read only the requested ordered window, decode only that window, and reject non-positive limits or negative offsets. Use them for long UI lists rather than loading every record first.
- `test/domain_records_diff_test.dart` covers incremental collection writes and pagination behavior. Changed Dart sources must still be formatted with the CI Docker image described above.

## Abstração de arquivos de estudo (io/web) — branch feat/estudos-web-arquivos

- `lib/servicos/arquivos/armazenamento_arquivos.dart` define `ArmazenamentoArquivos` (interface), `LimitesArquivos`, as exceções com mensagem pronta (`ArquivoMuitoGrandeException`, `DepositoCheioException`, `PermissaoPastaNegadaException`, `ArquivoNaoEncontradoException`) e `EstadoPastaEstudos`. A instância é `ArmazenamentoArquivos.instancia`, escolhida por `import '..._io.dart' if (dart.library.js_interop) '..._web.dart'`; testes podem trocá-la.
- `_io.dart` (Android/desktop): `dart:io` + `open_file`, a referência é o caminho absoluto; `importarSelecionado` devolve `XFile.path` sem copiar (comportamento anterior). `_web.dart`: só `dart:js_interop`/`package:web`; File System Access (`showDirectoryPicker`, handle persistido no IndexedDB `cronos_arquivos`/`config`, `queryPermission`/`requestPermission` com gesto) e fallback com bytes no IndexedDB (`meta`/`bytes`). `_web_core.dart` concentra a lógica sem navegador (portas `ProvedorDiretorioWeb`, `DiretorioWeb`, `DepositoBytes`, `AbridorWeb`) e é o que os testes cobrem com fakes.
- Referências em `caminhoLocal`: caminho absoluto (io), `web-pasta:<relativo>` (pasta do Chrome/Edge), `web-local:<id>` (bytes no IndexedDB).
- Limites: 100 MiB por arquivo (igual ao `.apkg`), 500 MiB no total do depósito do fallback. Excedido: exceção com mensagem, antes de ler o arquivo. Leitura em bytes, uma vez por operação.
- UI: `lib/telas/pasta_estudos_sheet.dart` (menu "Pasta de estudos" em `TelaBiblioteca`) trata semPasta/precisaPermissao ("Reautorizar pasta")/pronta/fallbackSelecao. `RecursosService`, `TelaBiblioteca` e `TelaMateriaDetalhes` não importam mais `dart:io`.
- Fora do escopo/pendente: `anki_import.dart`, `tela_flashcards.dart` (.apkg via `FilePicker.path` + SQLite temporário), `data_recovery_service.dart`, `assinante_service`, `backup_licenca_service`, `materiais_premium_service`, `tela_banco_questoes`, `tela_materiais` ainda usam `dart:io`; arrastar-e-soltar no fallback não foi implementado; `_headers` tem `object-src 'none'`, que pode impedir o visualizador de PDF em aba `blob:` (não testado em navegador real).
- Testes: `test/servicos/armazenamento_arquivos_test.dart`, `test/telas/pasta_estudos_sheet_test.dart`. Dependência nova: `web` (já transitiva) como direta.
