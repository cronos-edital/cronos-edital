# Project memory

## Free/Premium access

- The app opens as Free. `PremiumGate` is in-memory only; a persisted boolean never authorizes Premium.
- Free users are limited to three editais and see ads. Premium removes that limit and ads react to `premiumNotifier`.
- `SubscriptionService` exposes Google Play products `premium_monthly` and `premium_yearly`, drives product loading, purchases and restoration, and completes pending transactions.
- Google Play client checks are not authoritative server validation. A confirmed purchase directs the user to activate the device license instead of directly granting Premium.
- `OfflineLicenseService` verifies an Ed25519-signed token bound to a random per-installation code, with only `premium_monthly` or `premium_yearly` products and a future expiry. It is the current Premium authority. It has no online revocation and expiry relies on the device clock.
- The premium catalog screen is gated: without verified Premium it shows an invite to sign in and does not even fetch `catalog.json`. Sign-in goes through `AssinanteService`, which posts e-mail and password to the panel and receives the device's Ed25519 license; `OfflineLicenseService.activate` verifies it locally. Panel state alone never grants Premium.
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

- `tool/licenciadora/` is the license issuer: HTTP server, Neon PostgreSQL store and web panel for signing Ed25519 license tokens. It is a standalone Dart package with its own `pubspec.yaml`, so the app build ignores it and `flutter analyze`/`flutter test` do not cover it. Run `dart analyze` and `dart test` inside that folder.
- The Vercel project `licenciadora` connects to Neon resource `cronos-licenciadora-db`; its provider-managed `DATABASE_URL` must retain TLS. SQLite and container volumes are not valid production persistence on Vercel.
- The Ed25519 private key lives only outside the repository, in a local `.env` (gitignored) or Vercel secret. Its public counterpart must match `publicKeyBase64` in `lib/servicos/offline_license.dart`; a mismatch makes every issued license fail verification.
- The issuer payload contract is exactly `deviceCode`, `expiresAt` and `products`, mirroring `OfflineLicenseVerifier.verify()`. The earlier generator emitted `deviceHash`/`validoAte` and demanded a UUID device code, so no license it produced could activate Premium.
- Device codes are `^[A-Z0-9_-]{22}$`. A null validity now falls back to 365 days instead of emitting a token the app rejects for lack of expiry. Plan days map to `premium_monthly` below 365 and `premium_yearly` at 365 or more.
- `tool/licenciadora/test/licenca_generator_test.dart` replicates the app verifier rules, because `offline_license.dart` cannot be imported there (it depends on Flutter). Update it whenever the verifier changes.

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

- Issue #17 owns the signed-catalog publisher work that used to be the P3 item of #16. The public catalog is served by the licensing panel at `https://cronoseditais.vercel.app/catalog.json`, which forwards to the official repository; signed production publication remains pending.
- Decision: the app reads the catalog from the licensing panel, which forwards to `raw.githubusercontent.com/michel-softwares/Editais-Premium/`. The panel is the single Vercel project for Cronos Edital and also proxies edital files and card images, always with TLS and a restrictive extension allowlist. GitHub Pages is out.
- `CatalogoPremiumSecurity._origemPermitida` accepts relative URLs, absolute URLs on the panel host `cronoseditais.vercel.app`, and absolute URLs under `raw.githubusercontent.com/michel-softwares/Editais-Premium/`. Any other host is rejected.
- The panel normalizes the legacy catalog at the edge: `catalogoPremiumResumo` derives missing `titulo` from the edital folder, `orgao` from the `ÓRGÃO - EDITAL ...` pattern in `descricao`, and `ano` from the edital reference. Banca is never invented. Measured on 2026-10-03: 113 editais, 0 without title, 113 with órgão and ano, 96 with banca, 0 parsing residues.
- That normalization reaches only `/api/meus-editais-premium`, the panel's own list. `_servirCatalogo` serves `/catalog.json` raw, so the residue reaches the device, where `CatalogoPremiumSecurity.limparParaExibicao` removes it before display (`test/catalogo_campos_decorativos_test.dart`). Fixing it in the panel body instead would rewrite the catalog and invalidate a future signed envelope, so the app-side cleanup is the deliberate location. Measured against the live body on 2026-10-03: 113 editais, 0 with residue, 0 without title, 0 without órgão, 17 without banca.
- Legacy catalog defects measured on the published file: 10 editais with empty `titulo`/`orgao` and a decorative-line residue in `banca`, all with `ano: 2026` while several describe 2022 editais, `cargo` filled with the ficha-informativa label, 103 of 113 sharing one generic `descricao`, 7 with `banca: "A definir"`. Causes are in the publisher parser (exact-string premium marker missing `CONCURSOS`; two `.txt` per TJPI folder picked by `readdir` order).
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
