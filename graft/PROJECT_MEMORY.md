# Project memory

## Distribuição dos aplicativos

- O APK administrativo (`tool/admin-mobile/`, pacote `com.cronoseditais.admin`) é exclusivamente interno: nunca publicar em GitHub Releases, repositórios públicos de downloads ou canais públicos. Pode ser compilado e instalado diretamente em dispositivos autorizados.
- Apenas o APK do app de concursos (`com.cronosedital.app`) deve ser publicado para download no GitHub. Não confundir a build interna do admin com a release pública do app principal.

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
- Final architecture (issue #19, merged as `8f1be03`): one Vercel project `licenciadora` serves the public catalog, the edital file/image proxy, subscriber licensing and the admin panel. The runtime boundary is `SERVICE_MODE=public|admin|combined`; production runs `combined`, so the Ed25519 signing key shares a process with the public catalog. Authorization is by session role: subscriber routes accept `USUARIO`, admin routes accept `ADMIN`, unknown `/api/**` is denied.
- `tool/licenciadora/lib/configuracao_servico.dart` and `lib/politica_rotas.dart` hold that configuration and route policy; `test/configuracao_servico_test.dart` and `test/politica_rotas_test.dart` guard it. `test/adminlte_assets_test.dart` guards that the panel loads only local assets.
- The panel vendors AdminLTE 4 and Bootstrap 5 under `tool/licenciadora/web/vendor/` and serves `/vendor/**` from `web/`. Without that route the premium-edital proxy would forward those paths upstream instead of serving the panel.
- The approved notification design is documented in `DOCS/NOTIFICACOES_EDITAIS_PREMIUM.md`: an admin selects an eligible subscriber from an edital card, the panel persists a notification bound to that subscriber's one registered device, and the app shows a persistent inbox rather than opening a deep link on the administrator's browser. Device delivery API authentication must require both the stored active license token and its matching device code; the code alone is not a queue credential. The app polls at startup/resume, retains read history, and opens the Premium screen only after the subscriber taps a notification. Push/FCM, multi-device users, deletion and resend are out of scope.

## Premium notification inbox, delivered on `feat/notificacoes-editais-premium`

- `notificacoes_editais` lives in the Neon store with `(dispositivo_id, criado_em DESC)` and a partial index on unread rows. The queue is keyed by device, not user: swapping the device drops the history, which is deliberate.
- `BancoLicencas` exposes `listarDestinatariosDeNotificacao`, `criarNotificacaoEdital`, `caixaDeNotificacoes` and `marcarNotificacaoComoLida`. `_dispositivoAutenticado` is the single authentication point for the device API: it joins `dispositivos.device_hash` with `licencas.codigo`, requiring `ativa = TRUE` and `valido_ate > NOW()` on the same row.
- Route policy: `RouteAccess.deviceNotification` covers `GET /api/dispositivo/notificacoes-editais` and `PATCH /api/dispositivo/notificacoes-editais/:id/lida` in `public` and `combined` modes; `POST /api/admin/usuarios/:id/notificacoes-editais` exists only in `admin`/`combined`. Unknown `/api/**` and any other method on these paths stay denied. Verified by exercising all three `ServiceMode` values, not only the combined production mode.
- `OfflineLicenseService.activeToken()` is the only path from the UI to the license token. It re-verifies signature, expiry and device binding before returning, so an expired local license cannot authenticate the queue either.
- `NotificacoesEditaisService.carregar()` never throws on network or authorization failure: it returns the preserved history with `CaixaNotificacoes.erroDeSincronizacao = true`. Only a genuinely empty authorized response means "no deliveries". `marcarComoLida()` does throw, because a silent failure there would navigate away from an item the server never marked read. It also reads the mirrored row before decrementing `unreadCount`, so a repeated tap cannot drive the counter negative.
- Local cache is a single JSON blob at `notificacoes_editais_cache_v1` in SharedPreferences, per device and not schema-versioned. A format change must read a version field before discarding it.
- The badge on the home screen listens to `NotificacoesEditaisService.instance.naoLidas` (a `ValueNotifier<int>`); no screen polls. Lifecycle sync lives in `_CronosEditalAppState`, a `WidgetsBindingObserver` that syncs on `resumed`, with the first load in `_inicializarAplicacao()` after the license resolves. Without an active license the service makes no network call.
- Coverage: `test/banco_licencas_test.dart` (real TLS PostgreSQL), `test/politica_rotas_test.dart`, `test/painel_notificacoes_editais_test.dart`, `test/notificacoes_editais_service_test.dart`, `test/tela_notificacoes_editais_test.dart`, plus a badge assertion in `test/tela_inicial_simulados_test.dart`.
- Not yet done: no production deploy and no post-deploy check of `/catalog.json` or the protected routes. Everything was validated against a disposable TLS PostgreSQL and test credentials only.
- The standalone admin Flutter app routes operational delivery through `tool/admin-mobile/lib/ui/premium_editais_page.dart`: it loads `GET /api/meus-editais-premium`, presents an edital-first delivery sheet, and only offers recipients with an active user, released device, active license and future validity. `UsersPage` deliberately has no delivery action; it keeps registration, editing, activation and device release. Coverage: `test/ui/premium_editais_page_test.dart` and `test/ui/admin_app_test.dart`.

## Subscription configuration and issue #7

- The client configuration is present: `in_app_purchase` and `in_app_purchase_android` are direct dependencies, and `SubscriptionService` uses the exact product IDs `premium_monthly` and `premium_yearly`.
- Purchase processing accepts only a current Google Play purchase for `com.cronosedital.app`, the requested product, Billing Client purchased state, and nonempty token and signature. It completes pending purchases but does not make the client-side result the Premium authority.
- The unresolved portion is Play Console configuration: both subscriptions need active products, base plans/offers and prices. Validation also needs an authorized Internal Testing account to perform purchase, restoration, cancellation and expiry. This session has an authorized device but no Play Console access or explicit authorization to create a charge.
- Issue #7 is explicitly tracked as a future correction until the Play Console and authorized tester prerequisites are available; it must not be closed from client-only checks.

## Web security and issue #10

- `flutter build web --release` produces `build/web/` with `index.html`, `sqlite3.wasm`, `sqflite_sw.js` and `_headers`; a local HTTP smoke check returned 200 for all four and Chrome headless loaded the compiled HTML.
- The raw GitHub Premium catalog endpoint responded with `Access-Control-Allow-Origin: *` to an Origin request on 2026-10-01. Revalidate this published CORS contract whenever the catalog host changes.
- On 2026-10-03 both catalog endpoints were re-measured. Panel `https://cronoseditais.vercel.app/catalog.json`: 200, 84.118 bytes, `cache-control: public, max-age=300`, no `ETag`, body SHA-256 `cecd5aef20ea0977ff56b1e9eae1091b729964c6890957ee28e5d8a38afe0151`. Origin `raw.githubusercontent.com/michel-softwares/Editais-Premium/main/catalog.json`: 200, 98.601 bytes, `max-age=300`, `etag: "4ea6f09b…"`, body SHA-256 `051275e4206ea6f4d610a887a2daa90b16ee57fa1535d6d70e1ee87c1dd7aafd`. Both carry 113 editais, 12 fields, no envelope, no per-edital `sha256`/`tamanhoBytes`, all file URLs relative, 11.466.920 bytes of edital files. GitHub Pages is not enabled (`michel-softwares.github.io/Editais-Premium/catalog.json` returns 404).
- The bodies differ in bytes because the panel re-encodes the JSON when forwarding. Never compare a hash across panel and origin; verify integrity per edital with `sha256`.
- The `ETag` of the origin is not the SHA-256 of the body (`4ea6f09b…` versus `051275e4…`). Treat it as opaque, useful only for conditional revalidation. The panel emits no `ETag`, so a 304 path does not exist through the front door today.
- Canonical payload with real `sha256`/`tamanhoBytes` measures 95.126 bytes, SHA-256 `ea489f1fca9499c31f610a71b0db11eb93d4e63b7664867b80b64804234cc38c`; the same computation through the app's Dart `_canonicalJson()` returns `bytes=95126`; app limit is 2 MiB (22x margin).

## Signed premium catalog and issue #17

- Issue #41's client-side boundary: unsigned legacy catalogs remain listable but cannot install or update an edital. On installation, revalidate the cached Ed25519 envelope with the pinned production public key, select the signed item by ID, and check signed SHA-256 and byte length for both cached and downloaded files. The old `premium_catalogo_cache_signed` preference is not an authorization source. The test-only public-key override is rejected when assertions are disabled (release). Remove legacy *listing* only after every production publisher/proxy serves signed envelopes and clients have migrated; do not restore unsigned import as a compatibility workaround.
- The app's catalog, premium quota, subscriber login/license and notification calls now target `https://api.tapiocageek.com.br`; only the HostGator host may serve Premium card images. The HostGator `/catalog.json` endpoint returned HTTP 200 with a legacy (`atualizadoEm`/`editais`) catalog during verification; the old Vercel endpoint is not an app data source. A signed production catalog served by HostGator is a deployment prerequisite for Premium installations after issue #41. Do not distribute the new APK until publisher/proxy signature and file hashes are verified end-to-end on HostGator.

## Historical catalog architecture (superseded by HostGator routing above)

- Issue #17 owns the signed-catalog publisher work that used to be the P3 item of #16. The public catalog is served by the licensing panel at `https://cronoseditais.vercel.app/catalog.json`, which forwards to the official repository; signed production publication remains pending.
- Decision: the app reads the catalog from the licensing panel, which forwards to `raw.githubusercontent.com/michel-softwares/Editais-Premium/`. The panel is the single Vercel project for Cronos Edital and also proxies edital files and card images, always with TLS and a restrictive extension allowlist. GitHub Pages is out.
- `CatalogoPremiumSecurity._origemPermitida` accepts relative URLs, absolute URLs on the panel host `cronoseditais.vercel.app`, and absolute URLs under `raw.githubusercontent.com/michel-softwares/Editais-Premium/`. Any other host is rejected.
- The panel normalizes the legacy catalog at the edge: `catalogoPremiumResumo` derives missing `titulo` from the edital folder, `orgao` from the `ÓRGÃO - EDITAL ...` pattern in `descricao`, and `ano` from the edital reference. Banca is never invented. Measured on 2026-10-03: 113 editais, 0 without title, 113 with órgão and ano, 96 with banca, 0 parsing residues.
- That normalization reaches only `/api/meus-editais-premium`, the panel's own list. `_servirCatalogo` serves `/catalog.json` raw, so the residue reaches the device, where `CatalogoPremiumSecurity.limparParaExibicao` removes it before display (`test/catalogo_campos_decorativos_test.dart`). Fixing it in the panel body instead would rewrite the catalog and invalidate a future signed envelope, so the app-side cleanup is the deliberate location. Measured against the live body on 2026-10-03: 113 editais, 0 with residue, 0 without title, 0 without órgão, 17 without banca.
- Legacy catalog defects measured on the published file: 10 editais with empty `titulo`/`orgao` and a decorative-line residue in `banca`, all with `ano: 2026` while several describe 2022 editais, `cargo` filled with the ficha-informativa label, 103 of 113 sharing one generic `descricao`, 7 with `banca: "A definir"`. Causes are in the publisher parser (exact-string premium marker missing `CONCURSOS`; two `.txt` per TJPI folder picked by `readdir` order).
- Publisher pipeline today is `build-catalog.yml` running `node scripts/build-catalog.mjs . catalog.json` plus an auto-commit. It computes no hash, no size, no signature, and no private key is in the repository.
- The signed-catalog plan, the hosting comparison and the implementation steps are in `DOCS/ISSUE_17_CATALOGO_PUBLISHER_PAGES.md`. Decision: the panel keeps serving the catalog and keeps forwarding from `raw.githubusercontent.com`; GitHub Pages would only document the catalog, never feed the app.
- Because the panel re-encodes the forwarded body, a future signed envelope must be passed through byte-for-byte, or the signature must be applied after the rewrite. Otherwise every signature breaks in production while the publisher's own tests stay green.

## Issue #41 closure: signed catalog in production and legacy-listing removal

- Production `api.tapiocageek.com.br` is a Laravel app at `/home2/henr9328/cronos_api` (not the Dart/vanilla-PHP tooling in this repo). `App\Services\Catalog` now reads only `CRONOS_CATALOG_DIR` (`/home2/henr9328/cronos_catalog_premium`, outside every vhost document root) and verifies the Ed25519 envelope against `CRONOS_CATALOG_PUBLIC_KEY` before serving `catalog.json` or any `arquivos/<sha256>.json`. It no longer fetches `raw.githubusercontent.com/michel-softwares/Editais-Premium`.
- The 116 historical editais were preserved as `estado: "pendente"` (no `arquivo`/`sha256`/`tamanhoBytes`); they are listed in the app but cannot be installed. `CatalogoPremiumSecurity` (mobile) and `App\Services\Catalog` (Laravel) share the identical contract: `pendente` has no asset fields, `disponivel` requires `arquivo` matching `arquivos/<sha256>.json`, a 64-hex `sha256` and a positive `tamanhoBytes` that round-trips through canonical JSON signing.
- The production signing key pair was generated offline (outside HostGator) under `/home/henrique/GIT/secure/generated/catalogo-premium-ed25519.{secret,public}`; the private key never touched any repository or server. The app's pinned `chavePublicaBase64Url` in `lib/servicos/catalogo_premium_security.dart` was rotated to match this key; any older APK pinned to a previous key will fail verification against the new production envelope (expected and intentional — it cannot be downgraded into accepting an unsigned catalog).
- **Condition to remove legacy-catalog listing compatibility** (the code path that still lists an unsigned/legacy catalog for display without installing from it): only once (a) every one of the 116 historical editais has been promoted from `pendente` to `disponivel` with a reviewed, hash-verified file published through `tool/licenciadora/php/bin/build_catalog.php` (or its PHP successor once the scraper is ported), and (b) telemetry/support confirms no installed client still depends on the legacy `editais`/`arquivoNome` shape for display. Until both hold, keep the legacy-listing path: it is read-only and cannot install, so it carries no integrity risk, only a UX difference for pending items.
- Release APK for `com.cronosedital.app` built from this state was verified signed with the production upload key (`SHA-256 311e3d48461dc740eedb5b0f96e586293fad2a4ef1fa13e886e61ab4708ffe55`, matching `ANDROID_RELEASE_CERT_SHA256`) via `apksigner verify --print-certs`. That release artifact was built and verified locally; it was not uploaded to Google Play or GitHub Releases in this session.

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

## Scraper de editais portado para PHP (issue de infraestrutura HostGator)

- `tool/licenciadora/bin/buscar_editais.dart` e `tool/licenciadora/lib/buscador_editais.dart` foram removidos. A varredura de PCI Concursos, Folha Dirigida, Gran Cursos e Diário Oficial agora vive em `tool/licenciadora/laravel/app/Services/EditalScraper.php` (extração HTML via `DOMDocument`/`DOMXPath`, sem navegador headless) e `app/Console/Commands/BuscarEditais.php` (comando `php artisan editais:buscar`, pensado para rodar via cPanel Cron Jobs).
- A aprovação automática que existia no buscador Dart foi removida de propósito: todo candidato entra em `editais_candidatos` com `status = 'pendente'`, e só se torna um edital de verdade (`editais`, `premium = 1`) através do fluxo de revisão humana já existente (`App\Services\CandidateReview` + `CandidatesController`). O scraper nunca grava direto em `editais`.
- Dedup por `link_fonte` (chave única) via `insertOrIgnore`, equivalente ao `ON CONFLICT DO NOTHING` do Dart/Postgres original.
- Testes: `tests/Unit/EditalScraperTest.php` (11 testes, paridade de extração HTML com as fixtures que existiam em `test/buscador_editais_test.dart`) e `tests/Feature/BuscarEditaisTest.php` (4 testes, incluindo idempotência e garantia de que nenhum candidato vira edital sem revisão). Suíte completa do Laravel: 47 testes.
- Pendência registrada, não resolvida aqui: **não existe job de CI para `tool/licenciadora/laravel`** (nem para a suíte da API em si, nem para este scraper) desde que o backend Laravel foi trazido pelo merge de `feat/laravel-backend`. Os 47 testes só foram verificados manualmente em container local com MySQL descartável; adicionar isso ao `.gitlab-ci.yml` é trabalho futuro.
- `tool/licenciadora/pubspec.yaml` perdeu a dependência `html` (só era usada pelo scraper removido); os demais 92 testes Dart de `tool/licenciadora` (banco de licenças, gerador de licença, política de rotas etc.) continuam intactos — esse diretório ainda tem ferramentas Dart vivas, não foi todo portado.
