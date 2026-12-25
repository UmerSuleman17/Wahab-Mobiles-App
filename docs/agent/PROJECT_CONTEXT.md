# Project context

Audited 2026-10-29 from the source tree and the project requirements.

## Product and stack

WM_APP is an offline-first Flutter app for a small business to manage products, stock, sales, purchases, customer/supplier balances, cash, expenses, receipts, reports, and backup. The intended initial use is one local business and admin, without cloud sync or multiple users.

- Flutter 3.24.5 / Dart 3.5.4.
- Riverpod 2.x for dependency injection and state.
- Drift with local SQLite for persistence.
- On web, the same Drift database schema uses bundled `sqlite3.wasm` and an IndexedDB-backed VFS; every browser profile has its own origin-local database.
- GoRouter for navigation.
- flutter_secure_storage and device plugins are dependencies; their presence does not prove a feature is wired or secure.
- 23 Drift tables, 20 repositories, 17 services, 38 presentation screens, and 19 feature directories.

Latest checkpoint (2026-12-10): Schema v9 adds SQLite triggers for numeric type, finite range, and domain sign checks across the main financial, inventory, receipt, reminder, and ledger tables. Signed cash/stock movements and the existing negative-stock setting remain valid; old rows and REAL/double money representation are unchanged. Schema v8 receipt-reference checks and v7 normalized SKU/barcode uniqueness remain. Numeric guard tests pass **7/7**, report-service regressions **4/4**, and the full suite **388/388**. Targeted analysis reports **No issues found**; whole-project analysis reports only **20 info-level lints**, with no warnings/errors. Formatting reports 0 changes, and the web build passes in **211.1s**. The preview at `http://127.0.0.1:8899/` serves the shell, JavaScript, and SQLite WASM with HTTP 200 and the correct WASM MIME type. The app remains incomplete: historic numeric rows are not audited, PRD gaps remain, and native device/release acceptance is still open. See `DEVELOPMENT_STATE.md`, `NEXT_TASK.md`, and `COMPLETION_AUDIT.md`.

Historical checkpoint (2026-10-29): receipt, purchase, and sales histories stream saved rows, search relevant text, show honest states, and open saved records by ID. Product Details resolves saved category/supplier IDs into names. The Inventory tab reads saved products, derives stock metrics, supports search/category/status filters, and opens products by their real IDs. Splash startup retains its two-second default with injectable delay and focused route/error/disposal coverage. A temporary-file integration test verifies native SQLite sale, receipt, variant, stock, and cash persistence across close/reopen on the current host, followed by a second sale. Schema v6 includes masked saved-account metadata and nullable transaction references; Bank Transfer forms record the selected account without changing bank balances or physical cash. Portable v4/v5 and native staged v4/v5 restore paths are covered; restored accounts require re-entry. The focused financial regression suite passes **48/48** with clean targeted analysis. Its newest in-memory tests reconcile voided cash expense, cash sale, and purchase/supplier payment against active reports, balances, cash reversals, stock, and retained history. At the user's request, the full-suite rerun stopped after shard 0 passed **92/92** and shard 1 was interrupted after 7 tests; shards 1–3 remain unverified. The previous complete baseline was **331/331** before these cases. `flutter build web --no-pub` last passed in **319.9s** for the Inventory implementation. Native device lifecycle acceptance remains unverified.

## Structure and data flow

- lib/main.dart initializes Flutter and ProviderScope; lib/app.dart watches the router provider and builds MaterialApp.router.
- lib/core/routing/app_router.dart declares routes and the bottom-navigation shell.
- lib/core/database/app_database.dart defines the Drift schema at version 9. Foreign keys are enabled; additive migrations preserve mobile product fields, create/backfill default product variants, retain customer-payment void state, add masked saved-bank metadata and restricted saved-account references, and install SKU/barcode, receipt-reference, and numeric-guard triggers without rewriting business rows.
- lib/core/database/ledger.dart centralizes stock and cash movements, receipts, audit records, and rounding helpers.
- lib/data/repositories contains database access; lib/services contains business operations; lib/core/providers supplies Riverpod providers; lib/features contains screens.
- Sale, purchase, payment, expense, inventory, product, and stock-adjustment services use Drift transactions for multi-record changes. Critical inputs and ledger consistency now have focused coverage, but broad workflow testing remains incomplete.
- The feature UI remains mixed. Mission 03 added a shared Material 3 design foundation and adaptive shell; Mission 06 refined Dashboard, Inventory, and Product list presentation. Inventory now uses saved product data with derived metrics and search/category/status filters. Splash, login, setup, customer directory/profile/payment history, supplier and purchase management, transaction history, product/catalog workflows, scanner, stock forms, cash and credit sale forms, receipt history/preview, reports including receivables, daily cash, and dashboard summary use saved provider/service data; other operational workflows remain incomplete.
- Mission 05 added browser file adapters and a wired Backup & Restore screen. Encrypted `.wmbak` v2 exports carry the complete versioned logical snapshot of all 23 Drift tables and restore transactionally after validation; legacy plaintext v1 imports show a warning. Web storage is local to the browser profile, has no sync, and uses a single-tab IndexedDB mode with a visible warning.
- Mission 04 stores only masked bank-account metadata in Drift and keeps full identifiers in the secure-storage plugin. Bank Transfer forms save the selected account as transaction attribution only; they do not post bank balances or physical cash. Both portable and native restore flows require account identifiers to be entered again. Customer profile, payment, and credit-sale entry flows are wired; the secure-storage web backend is experimental and requires localhost or HTTPS. WhatsApp reminders are manual drafts only, with no automatic delivery.

## Verified gaps and risks

1. **Residual authentication security:** New PINs use salted Argon2id and valid legacy records migrate only after successful login. New portable backups use passphrase encryption; legacy v1 imports are unencrypted and warned. UI retry throttling can still be bypassed by direct local database edits, and the session is process-local.
2. **Setup completeness:** Setup atomically saves business identity, currency, opening cash, default receipt settings, admin PIN, and audit records, then routes to login. Logo, opening bank/inventory, and custom receipt footer/tax fields are not included.
3. **Navigation:** the product-detail edit path and its stock-in/out paths were corrected in the 2026-10-27 scanner loop. Other screen path mismatches still need source verification.
4. **Mock state:** Dashboard metrics, Inventory, and Product lists use saved provider data, and the customer receivables report reads saved credit sales. Other business screens may still contain preview or unwired states and require source-by-source acceptance.
5. **Backup restore:** the Mission 04 repair now checks integrity, foreign keys, schema version, and a full SQLite schema signature from a fresh in-memory `AppDatabase`, then stages, closes, replaces, reopens, and rolls back on failure. Temporary-database tests cover invalid files, missing primary/unique constraints, an unexpected financial trigger, valid reopen, and injected reopen failure. Android/device behavior and concurrent restores remain unverified.
6. **Money representation:** persisted money uses REAL and Dart double. The rounding helper does not itself establish exactness for every intermediate calculation or currency.
7. **Tests:** the most recent full-suite baseline before supplier management passes 251/251; the supplier/purchase/payment focused run passes 30/30. Changed supplier Dart files analyze cleanly. Full end-to-end/restart workflows remain limited.
8. **Scanner:** manual barcode/SKU lookup, fake camera-event routing, duplicate suppression, product detail/history, contextual routes, unknown-code prefill, and sales-origin Add-to-Sale are implemented and covered by focused tests. Exact scanned variants return to the existing sale form. Product persistence and stock form workflows are implemented in bounded slices. Physical camera hardware/permission behavior remains unverified.
9. **Route/auth and history:** hard deletes exist for some master data; foreign keys may restrict referenced records. Source inspection did not find physical delete paths for sales, purchases, cash, stock, receipts, expenses, payments, or audit history. Verify these guarantees with tests before release.
10. **Cash close:** Daily Cash and Cash Close use `CashService`; close amounts are validated and rounded, close/audit writes are atomic, and re-closing updates the unique business-date row. No bank/card settlement balance is implied by the physical cash summary.

## Codebase Memory index

The local Codebase Memory graph for WM_APP was indexed on 2026-10-15 in moderate mode: 1,584 nodes and 4,865 edges. It found AuthService.hashPin and its login/createAdmin/changePin callers. Static Dart call resolution is best-effort: verify graph claims against current source. The Codebase Memory MCP transport was unavailable in this continuation.

The index excluded .dart_tool, .idea, assets, and build by design, plus generated/ignored files and selected document formats. android/settings.gradle was partially parsed at lines 6 and 8. The project has no Git repository, so re-index manually after source changes rather than expecting Git-based watching.

## Suggested work sequence

1. Audit the PRD and existing service/ledger behavior for returns before choosing refund or reversal semantics; preserve exact variant links and financial history.
2. Continue remaining financial accounting/reversal and receipt decisions with focused service tests; preserve separate cash versus bank/card semantics. Portable backups may include masked bank-account metadata only; full account numbers are re-entered after restore.
3. Resolve the customer/credit scope conflict, then wire remaining repositories/services into screens and remove placeholders in bounded end-to-end feature slices.
4. Money currently uses SQLite `REAL`/Dart `double` with two-decimal rounding and formatting; setup stores a free-text currency label without ISO precision metadata. Supported currencies and a future exact-money migration remain undecided. See `DECISIONS.md` for the verified current boundary and migration requirements.
5. Complete backup encryption, platform-specific auth/session review, and native build verification when toolchains are available.

## Historical Mission 07 state (2026-10-26)

- A-17 baseline repair, A-01 PIN security/access control, bounded A-02 setup persistence, the first A-08 financial validation slice, A-06 product/stock invariants, A-09 transaction-history backend and read-only screen integration, and the A-15 false-sent reminder correction are implemented. Customer-payment receipts and history-preserving void lifecycle are now covered by service/database tests; bank/card accounting and user-facing payment controls remain.

## Mission 04 variant foundation (verified, 2026-10-27)

- Schema version 3 adds `ProductVariants` and nullable variant links on sale items, purchase items, and stock transactions. Existing products receive one deterministic default variant; migration keeps product/transaction/receipt IDs and financial history intact.
- Product repository create/update mirrors catalog metadata to the default variant. The transactional ledger moves the requested variant and recomputes `Products.quantity` as the sum of variant quantities. Sale/purchase creation and void reversals carry the same variant ID.
- Backup export/restore is schema-driven and includes the variant table and references. Product Details lists variants and supports add/edit plus removal of unused non-default variants. Opening stock is a ledger movement; variants with stock or any sale/purchase/stock history cannot be removed.

## Mission 04 customer-payment lifecycle (verified, 2026-10-27)

- Schema v4 adds `customer_payments.is_voided` and backfills payments of already-voided sales. New credit-sale down payments receive their own customer-payment receipt and use payment IDs for cash links.
- Individual payment void retains payment/receipt history, restores the active credit sale using the established rounded money convention, reverses linked physical cash, and records an audit entry. Legacy sale-ID cash references and sub-cent payment rows remain safely voidable. Sale void marks all linked collections void.
- Receipts and transaction history reflect void state; customer received totals exclude voided payments; linked cash reversals do not appear twice in transaction history; opening-balance rows remain visible. Portable backup tests preserve the void flag and receipt linkage.
- The full suite passes 190/190, including the historical variant identity fix. The current web build passes and the local preview at `http://127.0.0.1:8080/` returns HTTP 200. Bank/card movements, saved-account protection, and user-facing payment/void controls remain open.
- Drift code generation succeeded (249 outputs). The current full Flutter suite passes 134/134. Targeted Dart analysis reports no issues; the CLI also logs the known AppData telemetry access denial after analysis. Final web build passed in 224.4 seconds and `http://127.0.0.1:8765/` returned HTTP 200.
- Stock form variant selection and history labels were verified in the subsequent stock workflow loop. Cash-sale and purchase line selection, non-default barcode lookup, saved sale/purchase receipt variant labels, and scanner-origin Add-to-Sale are implemented; returns and remaining report labels stay open.

## Mission 04 saved receipt preview (verified 2026-10-27)

- The receipt route now reads `ReceiptData` by receipt ID and shows saved business, receipt, party, line, total/payment, note, and void-state details with loading/error/not-found states.
- Sale and purchase line queries join the persisted variant and the preview uses the established variant label formatter. Receipt settings control business information and optional header/footer.
- Receipt service/provider/widget and variant-identity tests pass; the combined stock, variant, and receipt regression suites pass 30/30. Full-suite count is tracked in `DEVELOPMENT_STATE.md`. No database schema or financial ledger writes changed. Used variant identity fields are protected in ProductService and ProductVariantService. The current web build passes and its local preview returns HTTP 200.

## Mission 04 variant-aware stock workflows (verified 2026-10-27)

- Stock In/Out and adjustment forms share a provider-backed product/variant selector and route writes through existing transactional services. Stock Out checks selected-variant availability; adjustment preserves the configured negative-stock policy and atomic audit behavior.
- Product Details stock history displays the variant identity and retains date, reason, and quantity. Successful changes refresh the product, variant, stock-history, and transaction providers.
- Focused stock-form tests pass 9/9, stock-invariant tests pass 14/14, scanner tests pass 9/9, and the full suite passes 144/144 using in-memory/temporary fixtures.
- Targeted Flutter analysis found two informational test-helper lints and no warnings/errors. No platform build was run for this loop; the previous web build predates these UI changes.
- At that checkpoint, the next task was cash-sale line selection. Mission 04 remains in progress; see `NEXT_TASK.md` and `REPAIR_PROGRESS.md` for the current checkpoint.

## Mission 04 variant-aware cash sales (verified 2026-10-27)

- Create Sale now supports multiple product/variant lines, exact `variantId` submission, per-variant selling-price defaults, line removal, rounded subtotal/discount totals, optional notes, and cash-only payment through the existing `SaleService.createCashSale` transaction.
- The form validates finite positive quantities/prices and follows the service's discount rule. It guards repeat submissions, preserves the cart after service errors, and invalidates product, variant, stock-history, and transaction-history providers after success.
- Nine focused cash-sale widgets, including repeat-submit guarding, and the existing non-default sale/void regression pass. Full Flutter suite passes 153/153; targeted analysis reports no issues. No platform build was run for this loop.
- Next bounded task: variant-aware purchase line items; customer/credit scope remains blocked by the PRD §23 versus §§51–58 conflict.
- Full Flutter tests pass 97/97. `dart analyze --format machine lib test` exits 0 with 38 info diagnostics and no warnings/errors. Final web build after A-15 passed in 105.0 seconds. The preview is running at `http://127.0.0.1:8765` and returned HTTP 200 for the app shell.
- Current 58-section PRD status: 1 PASS, 51 PARTIAL, 5 FAIL, 1 BLOCKED. The unresolved blocked item is the PRD's customer/credit scope conflict (§23 vs §§51–58).
- A-06 validates finite nonnegative product prices/quantities, normalized optional SKU/barcode values, and transactional ledger-backed stock changes. The Inventory tab now shows repository-backed rows, metrics, and search/category/status filters; legacy product-code duplicates are not audited and no unique index/migration was added. A-09 transaction history uses repository data and exposes search and filters with loading/empty/error coverage. A-15 returns due reminders without falsely marking them sent, but has no scheduler or delivery workflow. A-14 now builds saved-data itemized sale/purchase PDFs and payment vouchers, with print/share actions on the loaded preview; platform dialogs, Unicode/RTL glyph coverage, and actual PDF visual rendering remain partially unverified. Current test and build evidence is in `docs/agent/COMPLETION_AUDIT.md`, `docs/agent/DEVELOPMENT_STATE.md`, and `docs/agent/NEXT_TASK.md`.

## Mission 02 audit update (2026-10-15)

- Full 58-section PRD classification and service/repository/database review: `docs/agent/BACKEND_AUDIT.md`. Classification coverage is 58/58 sections, not an implementation percentage. PRD §23/final scope defers customer-credit work, while §§51–58 specify it; product scope needs a decision.
- Historical Mission 02 release-blocker note superseded by current source: `AuthService` verifies versioned Argon2id PIN records and migrates valid legacy Base64 credentials after successful login. `BackupService` now validates staged candidates, integrity, foreign keys, schema, and rollback/reopen behavior. Do not use real business data for restore testing; Android/device and concurrent-restore behavior remain unverified.
- Financial services commonly use Drift transactions, but sales/purchases accept invalid signed values and overpayments; repository-level void/stock-history methods can bypass reversals. Cash opening/bank accounting, reminder execution, and customer collection receipt/void paths are incomplete.
- Only login and splash currently consume providers from feature screens; setup is not persisted and the dashboard is placeholder data. Broad UI integration is not ready.
- Mission 02 added `test/backend_integrity_audit_test.dart` using only `NativeDatabase.memory()`. Its Flutter invocation did not return output, so it is not verified and must not be counted as passing coverage.
- Current Codebase Memory index after the Mission 03 UI changes: 1,602 nodes / 4,937 edges; static call resolution remains heuristic. The index does not include `docs` and has a partial parse in `android/settings.gradle` lines 6 and 8.

## Mission 03 UI foundation update (2026-10-15)

- Loop 1 updated shared colors/theme, design tokens, common states/summary cards, responsive shell, and Dashboard presentation sizing; five existing routes and scanner navigation remain available. Nine focused UI checks pass, including production route coverage, amount contrast/text scaling, and Dashboard layout at 320×700, 390×844, and 1024×900, with 2× text at 390×844.
- Dashboard presentation now fits these tested widths and enlarged text. It still uses placeholder values and has no provider integration; no financial workflows were added.
- `docs/agent/UI_UX_PLAN.md` is a historical 37-screen/19-feature baseline, not a current inventory. Use current source and `docs/agent/COMPLETION_AUDIT.md` for Mission 04 status; older UI implementation results are historical.
- No feature/backend integration was added. Loop 2 stays gated by the backup-restore and PIN P0s, setup persistence, route protection, and dashboard data readiness.
- Codebase Memory was re-indexed after the final responsive source changes: 1,602 nodes / 4,937 edges. Graph relationships remain static hints, `docs` is excluded, and `android/settings.gradle` lines 6 and 8 partially parse.

## Mission 04 backup-restore update (2026-10-15)

- The restore P0 has been repaired and verified. The validator compares the candidate's tables, indexes, triggers, and views to a fresh in-memory `AppDatabase`, in addition to SQLite integrity, foreign-key, version, table, and column checks. Restore stages the candidate and supports rollback after replacement/reopen failure.
- The latest Codebase Memory index has 1,621 nodes / 5,001 edges. It excludes `docs`; `android/settings.gradle` lines 6 and 8 remain partially parsed. Static call relationships remain hints to verify against source.
- Next implementation task is the P0 admin PIN KDF and safe legacy migration; Android/device restore behavior and concurrent restores remain unverified.

## Mission 05 web MVP update (2026-10-16)

- The web database opens `IndexedDbFileSystem` directly from the main page using `WasmSqlite3` and `WasmDatabase`. In the tested Chromium environment, Drift's worker compatibility probe stalled; the direct IndexedDB VFS passed close/reopen and browser-reload persistence checks.
- The browser app loaded its first-run setup and backup routes with no console errors. The single-tab notice is set for the selected `unsafeIndexedDb` mode. Browser storage clearing/private-browsing warnings are present in Backup & Restore.
- `flutter build web` passed; the served WASM response is `application/wasm`. 33 focused regression tests passed. Full-suite failures and analyzer telemetry limitation are recorded in `DEVELOPMENT_STATE.md`.
- Remaining product gaps are unchanged: admin PIN hardening/migration, setup persistence, route protection, financial validation, and placeholder business workflows. Do not infer that the rest of the app is business-ready from a successful web build.

## Mission 06 mobile UI update (2026-10-16)

- Shared theme/shell polish and presentation updates cover Dashboard, Inventory, and Product list. Dashboard preview data remains explicit; the six primary actions stay in the grid and Scan is in the header. Inventory Scan and Product Add remain in their screen app bars.
- The 15-test focused UI suite passes. Full-suite failures remain the two Windows `sqlite3.dll` loads and the pre-existing Splash pending-timer test. Analyzer output has info-only lints; exact command results are recorded in `DEVELOPMENT_STATE.md` and `UI_REDESIGN_PROGRESS.md`.
- This pass changed no business services or persistence. Most feature screens remain placeholders. Continue with salted/versioned admin PIN KDF and safe legacy migration before broad UI integration.

