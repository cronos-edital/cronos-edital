# Catálogo Premium Assinado em PHP Implementation Plan

> For agentic workers: REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Publicar 116 registros assinados sem permitir instalação de item sem arquivo íntegro.

**Architecture:** PHP CLI assina um manifesto offline e prepara artefatos imutáveis; HostGator serve apenas publicação local. O app Flutter valida assinatura, estado e bytes antes de importar. Scraper PHP será subprojeto posterior.

**Tech Stack:** PHP 8.3 Sodium, MySQL API existente, Flutter/Dart mobile, Docker para testes PHP.

**Spec:** `docs/superpowers/specs/2026-10-23-catalogo-premium-php.md`

## Global Constraints

- Preservar 116 IDs únicos do snapshot privado, sem consultar Michel e sem colocá-lo no webroot/repositório.
- Chave privada Ed25519 somente fora da HostGator e do repositório; chave pública correspondente fixada no app.
- Pendentes são visíveis e não instaláveis; disponíveis exigem arquivo local, SHA-256 e tamanho verificados.
- Não fazer deploy, push ou commit sem pedido explícito; manter alterações preexistentes nos worktrees.
- O subprojeto do scraper PHP é separado; nenhum novo backend Dart.

## Review Focus

- Arquivo externo ou URL legada em item pendente: preservar ID sem permitir download (Task 1/3).
- Objeto `estado:disponivel` sem arquivo/hash/tamanho: recusar manifesto (Task 1/2).
- Mesmo ID duas vezes: recusar em vez de selecionar um arbitrariamente (Task 1/3).
- Troca dos bytes entre assinatura e publicação: validação prévia e publicação imutável (Task 2/4).
- Catálogo antigo no cache do app: nunca instalar item legado nem interpretar flag de preferência como assinatura (Task 3).

---

### Task 1: Contrato mobile de estados assinados

**Files:** Modify `lib/servicos/catalogo_premium_security.dart` and `lib/telas/tela_editais_premium.dart` in worktree `/home/henrique/GIT/app_concursos-issue-41`; test `test/catalogo_premium_security_test.dart`, `test/telas/tela_editais_premium_instalacao_test.dart` there.

**Interfaces:** `validarCatalogo(envelope)` accepts `estado:pendente` without asset fields; `validarItemParaInstalacao(envelope,id:)` rejects pending and duplicate IDs; `validarArquivoDoCatalogo(...)` requires matching signed available item.

- [ ] Write focused failing tests: signed pending visible but direct/cache install rejected; available item without three asset fields rejected; duplicate ID rejected; available valid item still imports.
- [ ] Run `flutter test test/catalogo_premium_security_test.dart test/telas/tela_editais_premium_instalacao_test.dart` and confirm failures are behavioral.
- [ ] Implement status-aware schema and UI without weakening the existing Ed25519/hash/size checks; do not filter pending items merely because `arquivo` is absent.
- [ ] Rerun targeted tests and verify they pass.

### Task 2: PHP offline builder and signature

**Files:** Create `tool/licenciadora/php/src/signed_catalog.php`, `tool/licenciadora/php/bin/build_catalog.php`, `tool/licenciadora/php/tests/test_signed_catalog.php`; keep the snapshot at its existing private path.

**Interfaces:** `canonical_json(mixed $value): string`; `build_signed_catalog(array $records, array $reviewedFiles, string $privateKey): array` yields exact envelope; CLI reads explicit snapshot, reviewed-file directory, key path, output staging directory. Fixture interoperability with mobile `validarCatalogo` is a deliverable, not a guess about JSON encoding.

- [ ] Write failing standalone PHP tests: all 116 IDs preserved/pending, duplicate and malformed item refused, available asset hash/size computed from real bytes, tampering invalidates signature, canonicalization fixture agrees with Flutter for Unicode/nested maps; no key logged or copied to staging.
- [ ] Run tests via PHP 8.3 Sodium container; confirm expected failures, not missing extension errors.
- [ ] Implement canonicalization and builder with `sodium_crypto_sign_detached`; validate signature again and write staging files only on success; CLI must not overwrite an existing different manifest silently.
- [ ] Rerun PHP tests and Flutter cross-language fixture test, confirm green.

### Task 3: HostGator local-only read path

**Files:** Modify `tool/licenciadora/php/src/catalog.php`, `tool/licenciadora/php/src/api.php`; test `tool/licenciadora/php/tests/test_catalog.php` and add focused local publication tests (no remote network).

**Interfaces:** `catalog_source()` reads only configured local published manifest; file serving confines relative paths to approved directory. Existing `/catalog.json` and premium list endpoints remain callable.

- [ ] Write failing tests: local signed envelope served unchanged; pending still listed; traversal and symlink escape rejected; missing manifest/file fails closed; no request to historic origin; unrelated paths not served.
- [ ] Run PHP tests, confirm expected failures.
- [ ] Replace `CATALOG_ORIGIN`/`catalog_fetch` with local-only bounded reads and explicit deployment directory; ensure `catalog_list()` does not merge unverified DB entries as installable and does not drop the 116 pending IDs.
- [ ] Run whole PHP test suite; check existing API route tests and update only those whose intentionally obsolete remote contract changed.

### Task 4: Publish gate and final verification

**Files:** Extend `tool/licenciadora/php/bin/build_catalog.php` and tests; update deployment instructions inside `tool/licenciadora/php/README.md` if present, otherwise create a focused `tool/licenciadora/php/CATALOG_PUBLISHING.md`; adjust Flutter public key only after generating an authorized distribution key offline.

**Interfaces:** Staging output includes verified immutable assets plus manifest; deployment instruction sends assets first and manifest last; no automatic deploy or key transfer.

- [ ] Test that missing/changed reviewed file aborts publication, key file remains private, and a partial staging failure leaves previous published manifest intact.
- [ ] Run failing test, implement safe staging/validation, rerun until green.
- [ ] Verify exact 116 IDs and signed pending catalog with PHP; validate signature through Flutter test using generated public fixture key; run full PHP tests, `flutter test`, `flutter analyze --no-pub`, and local debug build.
- [ ] Inspect `git diff`/`git status` in both worktrees; report which code is local, which key/deploy prerequisites remain, and why production APK must wait. No push, commit, or deployment without explicit authorization.

## Separate follow-on plan

Create `2026-10-23-scraper-php.md` only after the catalog phase is accepted: port four HTML extractors with fixture parity and MySQL candidate queue, verify CI equivalence, then retire infrastructure Dart. This is not an implicit part of the first deploy.
