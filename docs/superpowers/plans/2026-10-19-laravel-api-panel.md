# Laravel API and Admin Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver one locally verified Laravel application that reproduces the published Flutter API, administrative panel, and Ed25519 license behavior without changing production.

**Architecture:** Create `tool/licenciadora/laravel/` as a standalone Laravel app. Routes are explicitly bound to the two hosts; focused services handle legacy authentication, licensing, catalog, quota and administrative mutations. Port the published Dart contracts, using the existing unmerged PHP prototype only as a comparison fixture, not as runtime code. Data migration and production cutover have a separate plan after this app passes its contract suite.

**Tech Stack:** Laravel 12, PHP 8.3, MySQL 8/MariaDB-compatible SQL, PHPUnit, libsodium, Docker for repeatable local tests. Composer security advisories block all currently resolvable Laravel 11 versions; do not bypass them. The Laravel 11 skeleton already installed on HostGator must be replaced or upgraded during deployment, after staging validation.

**Spec:** `docs/superpowers/specs/2026-10-19-laravel-hostgator-migration-design.md`

## Global Constraints

- Flutter remains unchanged until the new API passes compatibility tests; never embed the private key in the app or public directory.
- `api.tapiocageek.com.br` and `admin.tapiocageek.com.br` use one installation and distinct route/role boundaries.
- Preserve methods, paths, HTTP statuses, JSON shape, cookie `sessao` and device bearer authentication from `origin/main`; do not silently switch to Sanctum or Laravel default users.
- Never deploy to HostGator or modify its roots, Neon, or MySQL during this plan.
- Preserve existing uncommitted worktrees; implement on a fresh branch/worktree from `origin/main` plus the approved spec.
- Pin Composer dependencies and run tests in PHP 8.3; make `APP_DEBUG=false` and secret-free `.env.example` defaults.

## Review Focus

- Non-API path on public host must not expose the admin SPA, `.env`, or app source; add host isolation assertions in Task 1.
- Invalid JSON, oversized input, wrong content type and cross-origin mutation must return contract errors without debug traces; add cases in Task 2.
- Migrated legacy hash, expired session and wrong role must not authenticate; add cases in Task 2.
- Concurrent quota writes on the same device/month must never exceed three distinct editais; add MySQL integration test in Task 4.
- Existing license with mismatched public key or malformed seed must fail explicitly without issuing a bogus license; add cases in Task 3.

---

### Task 1: Scaffold and host boundaries

**Files:** Create `tool/licenciadora/laravel/{composer.json,artisan,bootstrap/app.php,config/cronos.php,routes/web.php,routes/api.php,.env.example,phpunit.xml}` plus standard Laravel skeleton files; test `tests/Feature/HostRoutingTest.php`.

**Interfaces:** `config('cronos.api_host')`, `config('cronos.admin_host')`; route groups `Route::domain(...)` with explicit `api` path prefixes. Future controllers live in `App\Http\Controllers\Api` and `App\Http\Controllers\Admin`.

- [ ] Write `HostRoutingTest`: `GET /api/health` on api host returns `{ok:true}`; `GET /api/admin/usuarios` on api host and `GET /` on api host never render admin SPA; unknown host does not match either route; `GET /` on admin host serves SPA shell only there.
- [ ] Run `php artisan test --filter=HostRoutingTest`; expect failure before routes.
- [ ] Scaffold Laravel 12 with Composer and only route-bound skeleton, package a dev container with PHP 8.3 extensions (`pdo_mysql`, `sodium`, `mbstring`, `xml`), use cached `vendor` in tests, and serve existing `tool/licenciadora/web` assets under the admin host only (copy/build path documented).
- [ ] Run `php artisan test --filter=HostRoutingTest` in the container; expect pass. Run `composer validate --strict`.
- [ ] Commit scaffold, host tests, and dependency lockfile.

### Task 2: Sessions and legacy authentication

**Files:** Create `app/Services/LegacyAuth.php`, `app/Http/Controllers/Api/AuthController.php`, `app/Http/Middleware/LegacySession.php`; modify `routes/api.php`; test `tests/Feature/LegacyAuthTest.php` and `tests/Feature/RequestPolicyTest.php`.

**Interfaces:** `LegacyAuth::authenticate(string $email, string $password): ?array`; `LegacyAuth::currentUser(?string $cookie): ?array`; `LegacyAuth::createSession(int $userId): array{token:string,hours:int}`; `LegacyAuth::logout(?string $cookie): void`. Preserve `usuarios.senha_hash/senha_salt`, `sessoes.token_hash/expira_em` per `origin/main:tool/licenciadora/lib/banco_licencas.dart` and `auth.php` in prototype; new sessions set Secure, HttpOnly, SameSite Strict host-only `sessao`.

- [ ] Write tests for POST `/api/login`, GET `/api/me`, POST `/api/logout` on each host: USUARIO only on api; USUARIO and ADMIN on admin (with `/api/admin/*` denied to USUARIO); migrated hash accepted; expired token rejected; wrong role forbidden; invalid JSON 400, body over 65536 bytes 413, wrong content type 400 and foreign Origin mutation 403 with no stack trace.
- [ ] Run `php artisan test --filter='LegacyAuthTest|RequestPolicyTest'`; expect failing cases.
- [ ] Implement credential/session service and middleware using DB query builder, exact legacy hashing and token algorithm verified against Dart and PHP fixtures. Explicitly disable Laravel CSRF only for machine API routes while enforcing origin/cookie policy; keep admin SPA and API protections distinct.
- [ ] Run focused tests, then `php artisan test`; expect pass.
- [ ] Commit auth and request policy.

### Task 3: Licenses and device notifications

**Files:** Create `app/Services/LicenseIssuer.php`, `app/Services/DeviceNotifications.php`, `app/Http/Controllers/Api/LicenseController.php`, `app/Http/Controllers/Api/DeviceNotificationController.php`; modify routes; tests `tests/Feature/LicenseContractTest.php`, `tests/Feature/DeviceNotificationsTest.php`.

**Interfaces:** `LicenseIssuer::issue(int $userId): array` and `LicenseIssuer::register(int $userId, string $deviceCode): array`; `DeviceNotifications::list(string $bearer, string $deviceCode): array`, `::markRead(int $id, string $bearer, string $deviceCode): array`. Use sodium `sodium_crypto_sign_detached`, base64url seed and payload formatting byte-for-byte compatible with Flutter `lib/servicos/offline_license.dart`.

- [ ] Write tests for existing valid license, newly signed license verifiable by Flutter-compatible public key fixture, malformed private key, mismatched key, inactive user/device, duplicate device, missing token, foreign-device notification, repeated mark-read; assert status and JSON shape against Dart/prototype fixtures.
- [ ] Run focused tests; expect failure.
- [ ] Implement signing, device binding, renewal and notification queries transactionally; key only from environment, never logged or returned. Reject unsafe key mismatch at startup/check before issue.
- [ ] Run focused tests and `php artisan test`; expect pass; run Flutter verifier test against one PHP-produced non-production fixture.
- [ ] Commit licenses and notifications.

### Task 4: Catalog, leads and quota

**Files:** Create `app/Services/Catalog.php`, `app/Services/FreeQuota.php`, `app/Http/Controllers/Api/CatalogController.php`, `app/Http/Controllers/Api/LeadController.php`; modify routes; tests `tests/Feature/CatalogQuotaTest.php`, `tests/Feature/LeadsTest.php`.

**Interfaces:** `Catalog::list(): array`; `FreeQuota::status(string $deviceCode): array`; `FreeQuota::consume(string $deviceCode, string $editalId): array`. Catalog origin and path validation must follow published `catalogo_premium.dart` and prototype `catalog.php`.

- [ ] Write tests for public/premium catalog shape, safe asset paths and invalid upstream, anonymous leads validation, quota GET/POST replay of same edital, fourth distinct edital 403, blank or too-long deviceCode 400, and simultaneous MySQL requests never granting more than three.
- [ ] Run focused suite; expect failure.
- [ ] Implement bounded upstream retrieval, SQL persistence, MySQL advisory locking with guaranteed release, UTC month calculation and error responses.
- [ ] Run focused tests including MySQL concurrency, then full suite; expect pass.
- [ ] Commit catalog, leads and quota.

### Task 5: Administrative API and panel

**Files:** Create `app/Http/Controllers/Admin/{UsersController,SettingsController,EditaisController,CandidatesController,LeadsController}.php`, `app/Services/CandidateReview.php`; modify routes and admin asset serving; tests `tests/Feature/AdminContractTest.php`, `tests/Feature/AdminPanelTest.php`.

**Interfaces:** Existing `/api/admin/*` paths and method/status/payload from published Dart and existing admin SPA `tool/licenciadora/web/app.js`; `CandidateReview::review(int $id, string $action, array $data): array` uses one DB transaction.

- [ ] Inventory every SPA fetch call and published Dart route; write tests for users CRUD/activation, license grant, settings, editais CRUD, leads and CSV, candidate list/statistics/review, notification creation, disabled user, duplicate emails and invalid paths; assert anonymous and USUARIO get denied.
- [ ] Run focused suite; expect failure.
- [ ] Implement controllers in small domain units with bound parameters/validation, UTC serialization, transactions around candidate decisions. Adapt SPA API base to same-origin admin host, preserve HTML escaping and avoid secrets in static assets.
- [ ] Run focused suite and full suite; expect pass; browser-test the packaged admin SPA against local Laravel using fixtures.
- [ ] Commit admin API and assets.

### Task 6: Whole-app verification and handoff to data plan

**Files:** Create `tool/licenciadora/laravel/README.md`, `tests/Feature/ContractSmokeTest.php`; update `.env.example` and deployment documentation; no production `.env`.

**Interfaces:** Smoke suite exercises both hosts on one process and database; release artifact is the Laravel directory plus Composer lock and validated assets, not a production deployment.

- [ ] Write smoke tests for login→register→grant→verify→catalog→logout and ADMIN/USUARIO isolation; assert `.env` and `/api/admin/*` cannot be fetched on api host.
- [ ] Run smoke test; expect failure until all path wiring is complete.
- [ ] Document PHP extensions, install commands, environment names and safe storage/permissions; state explicitly that migrations and root changes require separate approval and live inventory.
- [ ] Run `composer validate --strict`, `php artisan test`, PHP syntax checks and local HTTP smoke with `Host: api.tapiocageek.com.br` and `Host: admin.tapiocageek.com.br`; record actual output.
- [ ] Commit documentation and smoke tests; request whole-branch review before merge. Then write a separate data migration/staging/cutover plan using actual Neon inventory, not inferred fixture counts.
