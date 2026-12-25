# Next implementation task

## iOS TestFlight verification

Follow `docs/IOS_TESTFLIGHT.md` to register the bundle ID and configure the
Codemagic Apple integration. Run the iOS TestFlight workflow and inspect its
macOS build and signing logs. Verify camera, persistence, backups and PDF
sharing on an iPhone after Apple processes the build.

## Daily cash management

See DAILY_CASH_AUDIT.md for the feature audit and priority order. Signed cash totals and dashboard metrics are implemented and verified with 389 passing tests and a successful web build. Next address closing corrections and closed-day protection, including the treatment of physical cash differences in subsequent opening balances.

## Mission 04 repair checkpoint (updated 2026-12-10)

Mission 04 is active; the application is not complete. The 58-section baseline and new approved requirements are tracked in `COMPLETION_AUDIT.md` and `PRD/PRD_ADDENDUM_MISSION_04.md`. Current bug findings and loop evidence are in `BUG_AUDIT.md` and `REPAIR_PROGRESS.md`.

### Latest bounded loop: schema v9 numeric database guards (2026-12-10)

Schema v9 adds SQLite guards for finite numeric values and domain-appropriate signs across product/variant prices and stock thresholds, sale/purchase headers and lines, payments, expenses, receipts, reminders, and cash/stock ledgers. Cash and stock movements retain signed values, including negative stock when enabled and negative stock-history totals. No existing rows or money representation are changed.

Numeric guard tests pass **7/7**, report service tests **4/4**, and the full suite passes **388/388**. Targeted analysis reports **No issues found**. Whole-project `flutter analyze --no-pub` exits 1 for **20 info-level lints**, with no warnings/errors. Formatting reports 0 changes, and `git diff --check` exits 0. The web build passes in **211.1s**; `/`, `/index.html`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200, with the correct WASM MIME type. The local preview is running at `http://127.0.0.1:8899/`. Existing rows are not retroactively audited; other PRD and native/release acceptance remain open.

### Previous bounded loop: schema v8 receipt-reference integrity (2026-12-10)

Schema v8 adds SQLite triggers that enforce receipt type-to-transaction links and prevent deleting or changing IDs on receipt-linked transactions. Sale, purchase, customer-payment, supplier-payment, and credit-sale down-payment writes insert the transaction first and attach the receipt in the same existing transaction. Receipt-link tests pass **3/3**, receipt-list tests **5/5**, and the full suite then passed **381/381**.

### Previous bounded loop: database-enforced product code uniqueness (2026-11-15)

Schema v7 installs SQLite triggers on fresh databases and upgrades from earlier versions. They enforce trimmed, case-insensitive SKU/barcode uniqueness across products and variants on insert/update, while permitting the product/default-variant mirror. No existing rows are rewritten by the migration.

The three focused trigger tests pass **3/3**, the v1-to-current migration test passes **1/1**, native backup tests pass **15/15**, including v4 restore compatibility, and targeted analysis reports **No issues found**. The full suite passes **378/378**. Formatting reports **0 changed files** and `git diff --check` exits 0. The web rebuild passes in **194.8s**; the local shell matches the build output and `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200.

### Previous bounded loop: Settings category maintenance and native restore audit (2026-11-15)

Settings now exposes category create/rename/delete through a transactional service. Names are trimmed/validated, mutations are audited, and deletion is blocked while products use the category. Successful native staged restore now writes a value-free restore event to the reopened database; an audit-write failure rolls back to the original database. Restored bank-account re-entry metadata is updated transactionally.

Category service/widget tests pass **8/8**, native backup tests pass **15/15**, the pre-v7 full Flutter suite passed **375/375**, and targeted analysis reports **No issues found**. The preceding web rebuild and format/diff check passed. No business data was used.

### Previous bounded loop: portable backup audit events (2026-11-06)

Portable export records a value-free event after snapshotting; portable restore records one within the same transaction as row replacement, with rollback verified when the audit insert fails. The focused suite passes **16/16**, the full suite passes **366/366**, targeted analysis is clean, and whole-project analysis reports only **20 info-level lints** (exit 1). The latest web build passes in **117.2s** and the loopback preview returns HTTP 200 for the app shell and database assets. Native `.db` audit coverage and category CRUD remain open; native release/device acceptance and other PRD gaps remain.

### Previous bounded loop: login/logout audit events (2026-11-06)

Successful PIN logins now write a value-free admin login event atomically with clearing failed-attempt state. Settings logout records a value-free event and always clears the local session; an audit-storage failure shows a warning. The auth suite passes **13/13**, logout screen suite **2/2**, and the prior product suites pass **17/17** and **28/28**. Targeted analysis and formatting are clean. The subsequent full suite passes **366/366** after portable backup audit coverage was added. The current web build passes in **117.2s**; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200 at `http://127.0.0.1:8899/`.

### Earlier bounded loop: product audit coverage (2026-11-06)

Product creation is audited with or without opening stock, and product metadata changes are audited by changed field names. Existing stock quantity adjustments keep their own ledger and audit entries. Audit writes remain in the service transaction; a rejected audit insert rolls back the metadata edit. Focused stock/product tests pass **17/17**, product variant and product management tests pass **28/28**, targeted analysis is clean, and format reports **0 changed files**. The prior full suite passed **356/356** before this change; no web rebuild or full-suite rerun has been done for this loop.

### Latest bounded loop: receivables, reminders, and PIN audit trail (2026-11-06)

The dashboard now shows total open receivables, due-today and overdue amounts, and customers with balances. Its receivables header wraps on compact widths. The per-sale receivables report filters by status and sale-date range. Reminder templates are editable and persisted in Settings and feed customer-profile WhatsApp drafts; sends remain manual, with no scheduler or automatic delivery. The currency formatter regression is covered and fixed. Admin PIN changes and successful legacy credential upgrades write a value-free audit event atomically with the credential update.

All four Flutter test shards pass: **96/96, 97/97, 87/87, and 76/76** (**356 total**); the focused authentication suite passes **11/11**. Targeted analysis reports **No issues found** and format reports **0 changed files**. `flutter build web --no-pub` passes in **276.1s** and the local preview serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200. Native acceptance remains pending. Test fixtures use in-memory databases.

### Previous bounded loop: encrypted portable backups (2026-11-04)

New `.wmbak` exports use an Argon2id-derived key and AES-GCM under format v2. The user-entered passphrase is at least 12 characters and is not stored. The encrypted payload retains the existing schema-aware table snapshot and transactional restore; plaintext v1 imports still work and require explicit warning/confirmation. Native `.db` restore is unchanged. Service and screen suites pass **17/17**, targeted analysis is clean, formatting reports zero changes, and the browser target builds in **242.1s**. Full-suite and native-device verification remain incomplete.

### Previous bounded loop: credit-sale entry (2026-11-04)

The Credit Sale preview is replaced with a saved-customer and exact-variant form using the existing atomic `SaleService.createCreditSale`. It validates discount and payment bounds, requires a due date for open balances, supports Bank Transfer account attribution, and refreshes stock/customer/sales/transaction/receipt data after save. The screen explicitly says WhatsApp reminders are manually prepared and never sent automatically. The credit-sale form, existing cash-sale form, and financial regression tests pass **61/61**; the financial suite passes **49/49** and targeted analysis reports no issues. The refreshed web build passes in **218.3s**; the preview at `http://127.0.0.1:8899/` returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`. Full-suite/native verification remain incomplete.

### Next bounded task

Continue one incomplete PRD workflow from `COMPLETION_AUDIT.md`, prioritizing safe persisted workflows that need no unresolved product decision. Schema v9 now guards new/updated numeric writes, but legacy values remain untouched; do not scan a real business database or auto-correct old values. Keep currency precision and migration policy open until documented. Category CRUD, native restore audit, normalized SKU/barcode checks, receipt-link checks, and v4 backup compatibility are covered. Native `.db` backup creation has no current app caller; release/device acceptance remains pending. Preserve the §23/§§51–58 conflict, manual-only WhatsApp, attribution-only bank accounts, and process-local session behavior. Rerun focused checks and the full suite after source changes.

### Previous bounded loop: financial report/void reconciliation (A-08/A-16, 2026-10-29)

Added in-memory report/void reconciliations for cash expenses, cash sales, and purchase plus supplier payment. They verify active reports exclude voided business rows while cash-flow preserves balancing reversals, purchase void restores supplier balance, sale void restores stock, and receipt/ledger/audit history remains. A-16 source/test review found no app-level financial-history deletion methods; customer, product, and category guards now have in-memory coverage plus existing supplier, variant, and bank-account reference tests. Portable restore replaces table rows in one transaction; native restore stages the candidate and rolls back to the prior database on failure.

The focused financial suite passes **48/48**; targeted analysis reports **No issues found**; format reports **0 changed files**; `git diff --check` exits 0; and changed test/docs files have no trailing whitespace. At the user's request, the refreshed four-shard full-suite run was stopped: shard 0 passed **92/92**, shard 1 was interrupted after 7 tests, and shards 1–3 remain unverified. The prior full baseline was **331/331** before these three report-integration tests. Sharding avoids out-of-memory behavior. No production code, schema, dependency, money representation, or business data changed; fixtures use in-memory databases. No web rebuild was needed. Flutter's SDK cache is outside the writable workspace, so test/analyzer commands required SDK cache access. No restore was run against business data.

### Next bounded task

Resume the full test run at shard 1 and run shards 1–3 sequentially using the prior four-shard settings; shard 0 already passed 92/92. Then select a remaining A-08 gap from `COMPLETION_AUDIT.md`, preferably an in-memory customer collection/down-payment/report reconciliation, without expanding the unresolved credit/receivables scope. Preserve reversal/history semantics and the attribution-only bank-account decision. The A-16 deletion review has focused evidence for financial history and customer, supplier, product, category, variant, and bank-account guards.

### Completed bounded loop: native offline persistence across restart (A-12, 2026-10-27)

Added `test/offline_persistence_test.dart`, which uses a temporary file-backed SQLite database and the real product/sale/receipt services. It creates opening stock and a discounted cash sale, closes and reopens the database, verifies the saved sale, receipt, exact default variant, stock and cash rows, then records another sale after restart and checks the resulting balances/history. The focused test passes **1/1**, targeted analysis reports **No issues found**, `git diff --check` is clean, and the full Flutter suite passes **291/291**. This verifies native file-backed persistence on the current host; Android/iOS lifecycle behavior and browser-profile restart behavior remain unverified. No business database or production source was changed.

### Latest completed bounded loop: supplier-payment void UI (A-08/A-16, 2026-10-27)

Transaction detail now offers a confirmation-gated void action for unvoided supplier payments and invokes the existing transactional service. Success refreshes transaction history, receipt data, dashboard/reports, supplier balance, and payment options. In-memory tests verify confirm/cancel, restored supplier balance, one cash reversal under repeated calls, retained voided receipt/history, and unchanged physical cash for noncash payment. Financial transaction validation passes **23/23**, void UI **4/4**, targeted analysis reports **No issues found**, and full Flutter suite passes **290/290**. `flutter build web --no-pub` passes in **250.3s**; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200 at `http://127.0.0.1:9010/`. No schema, dependency, or business-data change was made.

### Latest completed bounded loop: expense-purpose service validation (A-08, 2026-10-27)

`ExpenseService.recordExpense` now trims purpose text and rejects blank/whitespace purposes before opening the transaction. Tests prove rejected calls leave expense, cash, and audit tables empty and valid trimmed purposes are consistent in the expense and cash rows. Financial transaction validation passes **21/21**, expense form **1/1**, expense history **2/2**, targeted analysis reports **No issues found**, and formatting is clean. The full Flutter suite passes **286/286**. No schema, dependency, or money representation changed; fixtures use an in-memory database.

### Latest completed bounded loop: Product Details related names (A-06/A-07, 2026-10-27)

`ProductDetailScreen` now resolves saved category and supplier IDs through repository-backed providers and shows the related names. Missing suppliers and failed category/supplier queries display explicit fallback states; products without relations show no empty rows. Product management tests pass **17/17** and stock/variant regressions pass **9/9**. Changed-file analysis reports **No issues found**; formatting reports zero changed files, and `git diff --check` exits 0. `flutter build web --no-pub` passed in **248.3s**; the app shell, `main.dart.js`, and SQLite WASM return HTTP 200 at `http://127.0.0.1:9010/`.

The preceding sales history loop also passes: four in-memory list tests, sales form/transaction regressions **23/23**, and detail regressions **2/2**; the saved list uses actual IDs, effective payment/void status, search, and truthful states. Its web build and localhost checks passed.

A-13 restore hardening is already implemented and must not be repeated. The customer/credit workflow remains blocked by the PRD §23/§§51–58 conflict. Do not treat this checkpoint as app completion.

### Latest completed bounded loop: offline receipt PDF/print/share (A-14, 2026-10-27)

The approved plan is implemented using saved `ReceiptData`: sales and purchases render itemized A4 receipts, while supplier/customer payments render distinct vouchers. Saved settings, exact variants, receipt numbers, dates, party/payment details, notes, void status, and saved totals are represented without writes or recalculation. The loaded preview exposes Print / Save PDF and Share PDF using the existing dependencies; cancellation and platform errors are handled without claiming delivery.

The full Flutter suite passes **309/309**; the three receipt output suites pass **20/20**; targeted analysis reports **No issues found**; formatting reports zero changed files; and `flutter build web --no-pub` passes in **293.6s**. The local preview at `http://127.0.0.1:9012/` serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200. Text/content and multipage tests pass. Visual raster inspection was unavailable because Poppler `pdftoppm` is not installed. Built-in PDF Helvetica fonts cover Latin/WinAnsi only; Urdu and other characters above U+00FF need a licensed offline Unicode/RTL font. Physical printer and native share-sheet behavior remain unverified.

### Next bounded task: continue A-08 financial reconciliation

Choose one concrete reconciliation gap from the audit and verify its source and in-memory/temporary-database behavior. Keep bank-account references as attribution only, preserve physical-cash separation and reversible history, and leave the PRD credit/receivables conflict blocked until product scope is decided. See `COMPLETION_AUDIT.md` for the remaining items; do not treat this checkpoint as application completion.

### Latest completed bounded loop: Bank Transfer account references (A-08, Mission 04)

Schema v6 stores restricted account references on sale, purchase, customer-payment, supplier-payment, and expense rows; account identifiers remain in `flutter_secure_storage`, and portable backups contain masked metadata only. Existing Bank Transfer screens use the searchable saved-account picker, require an account for a positive payment, and persist the reference atomically. Referenced accounts cannot be removed, and voids retain the reference. The user chose account attribution only: do not change bank balances or physical-cash entries.

Portable schema-v4/v5 backups remain importable, and native v4/v5 candidates migrate in a staged copy. Restored saved accounts require re-entry. Focused migration, backup, service, picker, and form tests pass **75/75**; the full Flutter suite passes **251/251**. Targeted changed-file analysis reports **No issues found**; whole-project analysis has 26 existing info-level lints. `git diff --check` is clean. `flutter build web --no-pub` passes in **254.9s**; `http://127.0.0.1:9010/` serves the app shell, compiled Flutter program, and SQLite WASM with HTTP 200.

The existing Credit Sale screen remains a placeholder under the earlier bounded-scope decision. `SaleService.createCreditSale` supports account attribution for a recorded down payment, but the screen does not call the service yet. Keep this limitation visible when selecting the next PRD slice.

### A-13 restore validation status: already implemented and tested

The older agent note describing size/schema-only validation is stale. Current `BackupService` upgrades supported v4/v5 candidates in a staged copy, checks SQLite `integrity_check`, `foreign_key_check`, current schema version, schema signature, and required table columns, then closes the database, saves a rollback copy, replaces, reopens, revalidates, and rolls back if reopening or validation fails. `test/backup_service_test.dart` covers malformed and incompatible inputs, valid restore/reopen, staged v4 migration, and injected reopen failure. Do not duplicate this repair. Restore was inspected only; no user database was opened or modified. Android/device and concurrent-restore behavior remain unverified.

Select the next implementation slice from the remaining unblocked Mission 04 gaps in `COMPLETION_AUDIT.md`. Keep the Credit Sale placeholder and the PRD §23/§§51–58 scope conflict explicit until receivables scope is decided. The v6 web build and preview are already verified.

### Latest completed bounded loop: transaction search and amount filters (A-09)

The transaction filter dialog now exposes inclusive minimum/maximum amount bounds while retaining existing type, status, date, and text-search behavior. Amount input must be finite and nonnegative; a maximum below the minimum is rejected before applying. The repository already performed case-insensitive title/subtitle search and inclusive amount filtering, so no business-service or persistence changes were needed.

The transaction-screen suite passes **10/10**, the in-memory repository suite passes **4/4**, and targeted analysis of the changed UI and test files reports **No issues found**. The latest full suite remains **219/219** and predates this focused slice. The fresh Flutter debug web preview at `http://127.0.0.1:9002/` serves the shell, `main.dart.js`, and `sqlite3.wasm` with HTTP 200; no release web build or native build was run here.

### Completed bounded loop: scanner lookup/navigation (A-07)

The scanner now supports manual barcode/SKU lookup, camera-event lookup, duplicate suppression, real product/detail/history providers, contextual product routes, unknown-code Add Product prefill, and Scan Again. Focused tests pass 9/9; the full suite passes 106/106. Full analysis found 38 informational lints and no warning/error diagnostics; Flutter 3.24.5 returns exit 1 for info-level findings, while targeted analysis of changed files found no issues. The web build passes and the preview at `http://127.0.0.1:8765/` returns HTTP 200. Physical camera behavior is not verified. Product form persistence, stock workflows, variants, and Add-to-Sale remain incomplete.

### Completed bounded loop: product form persistence and catalog list (A-06/A-07)

Add/Edit Product now loads existing data and saves through `ProductService`; scanned barcode prefill remains. The product list reads repository state and supports name/SKU/barcode search with loading/error/empty states. Focused product, scanner-integration and design suites pass 30/30; the full suite passes 112/112. Targeted analysis of seven touched Dart files found no issues. The web build passes and the preview at `http://127.0.0.1:8765/` returns HTTP 200. The widget test uses a recording service; DB-backed service tests separately cover duplicate IDs, ledger writes and rollback. Phone-specific fields, variants, stock-form persistence and Add-to-Sale remain incomplete.

### Completed bounded loop: mobile product type/specifications and v1 migration

Schema v2 adds General Product/Mobile Phone plus optional brand/model/RAM/storage/color. Legacy v1 products migrate to General while retaining existing values. Add/Edit and Product Details support mobile fields; portable backup export/restore preserves them. Product/migration tests pass 13/13; focused product/scanner/design suites pass 31/31; full suite passes 119/119; targeted analysis is clean; the web build and localhost return HTTP 200. The normalized variants table and variant-aware operations remain unimplemented.

### Completed bounded task: default-variant migration and transactional links

Schema v3, default-variant creation/synchronization, aggregate inventory updates, and sale/purchase/stock history links are implemented. Drift generation succeeded (249 outputs); the full suite passes 122/122, targeted Dart analysis reports no issues, the web build passes, and `http://127.0.0.1:8765/` returns HTTP 200. No business database was used.

### Completed bounded task: multiple-variant management

Product Details now lists the default and additional variants and supports adding, editing, and removing only unused non-default variants. Variant fields and codes are validated; SKU/barcode uniqueness spans products and variants. Opening quantities go through the ledger and update the parent aggregate atomically. Edits preserve quantity and require non-default variants to retain an identifier; variants with stock or any linked history cannot be removed. The full Flutter suite passes 134/134; focused service/widget suites pass 9/9 and 15/15; targeted analysis reports no issues before the known AppData telemetry access denial. Final web build passed in 224.4 seconds and localhost returned HTTP 200.

### Completed bounded loop: variant-aware stock forms and history

Stock In, Stock Out, and Stock Adjustment now select a product variant and call the existing transactional services with its ID. The forms show variant stock/prices, validate quantities and optional Stock In price, preserve service errors for correction, and refresh product, variant, stock-history, and transaction providers after success. Product Details history resolves each saved variant ID to a phone-spec or SKU/barcode label. A service test verifies variant adjustment quantity, parent aggregate, stock-ledger row, and audit record; the scanner route test still verifies product preselection without depending on the removed raw-ID placeholder. Focused stock-form tests pass 9/9, stock-invariant tests pass 14/14, scanner tests pass 9/9, and the full suite passes **144/144**. Targeted analysis has no warnings/errors and two informational style hints in test helpers. This loop did not rerun a platform build.

### Completed bounded loop: variant-aware cash sales

Create Sale now supports multiple product/variant lines, defaults to each variant's selling price, validates quantities/prices and discounts, calculates totals, records optional notes, and submits cash sales through the existing transactional `SaleService`. Submission is guarded, service errors preserve the cart, and success refreshes product/variant/stock-history/transaction providers. Nine focused widget tests and the existing non-default sale/void service regression pass; the full suite passes **153/153**. Targeted analysis of the four changed Dart/test files reports no issues. No schema, service, dependency, money representation, or platform build changes were made. Credit/receivables and scanner-origin Add-to-Sale remain outside this slice.

### Completed bounded loop: variant-aware purchase entry

Create Purchase now loads saved suppliers/products and supports multiple exact-variant lines. Blank purchase price defaults from the selected variant; quantity, price, discount, and payment status/amount are validated. Paid, partial, and pending entries call the existing transactional PurchaseService; the UI stays cash-only because bank/card ledger effects and saved accounts are separate unresolved accounting work. The service continues to own receipt, stock, cash-ledger, and audit writes. Submitted values are snapshotted; edits and route dismissal are blocked until the transaction completes. Fourteen focused widget tests pass, the existing non-default purchase/void regression passes, and the full suite passes **167/167**. Targeted analysis of the three changed Dart/test files reports no issues; formatting reports 0 changed files. No schema, service, dependency, money representation, or platform build changes were made.

### Completed bounded loop: non-default scanner variant matching

Scanned/manual variant barcodes and SKUs now resolve the exact variant, with stored and entered identifiers compared after whitespace trimming and case folding. Results display variant identity, stock, and selling price; Stock In/Out preserve the variant ID and preselect the correct variant. Editing the code clears old actions, stale async responses are ignored, and each search refreshes cached lookup data. Sixteen scanner tests pass, targeted analysis reports no issues, and the full Flutter suite passes **174/174**. The formatter reports 0 changed files; its process also reports the known AppData telemetry timestamp access denial. No service/schema/generated-code/dependency changes or platform build were part of this loop. Physical camera hardware, scanner-origin Add-to-Sale, returns, receipt/report labels, and payment/accounting work remain separate slices.

### Completed bounded task: customer collection receipts

Customer collections now create a `ReceiptType.customerPayment` receipt linked to the customer-payment record within the existing Drift transaction. The receipt uses the normalized amount and preserves customer, notes, and payment method for `ReceiptService`; a bank-method test verifies the receipt without a cash-ledger entry. The new regression failed before the fix and passes now. All 12 financial validation tests pass; targeted analysis is clean; read-only review found no issues. No schema, service-boundary, dependency, money-representation, or platform-build changes were needed.

### Completed bounded task: customer-payment receipts and void lifecycle (A-08/A-14)

Schema v4 adds a false-by-default void flag and marks collections belonging to already-voided sales during migration. New credit-sale down payments receive their own linked collection receipt and use payment IDs for cash references. Individual voiding is atomic and idempotent: it retains and marks the payment, restores the active credit-sale balance/status using the existing rounded money convention, reverses linked physical cash, and writes an audit entry. Legacy sale-ID down-payment cash links remain reversible. Sale void marks linked collections void; receipts and transaction history show that state, and payment totals omit voided collections. Bank/card voids remain outside the physical-cash ledger.

The v3 and v1 migration fixtures pass; financial (18/18), transaction history (3/3), migrations (2/2), and portable backup (6/6) focused suites pass. Targeted analyzer reports no source issues (the CLI exits 1 after its AppData telemetry access-denied diagnostic). Two read-only review passes found four edge cases; all have failing regressions and fixes, and final review found no remaining concrete issues. Portable backup coverage confirms the void flag, amount, and receipt link survive export/restore. The full Flutter suite passes **183/183**. No business database was used.

### Completed bounded loop: saved receipt preview and variant identity (A-14)

The receipt route now loads saved receipt data by ID instead of showing sample content. Sale and purchase receipt rows resolve their linked `ProductVariant`; the preview displays the exact RAM/storage/color/SKU or barcode identity and saved party, date, amounts, method, notes, void state, and configured business/header/footer details. Variant identity fields cannot be changed after stock, sale, or purchase history exists; price and minimum-stock edits remain available. Loading, retryable error, and not-found states are included.

The focused stock-invariant, variant metadata, and receipt suites pass **30/30**; the full Flutter suite passes **190/190** after the historical-identity review fix. `flutter build web --no-pub` passed in 191.8 seconds, and the local preview at `http://127.0.0.1:8080/` returns HTTP 200. Targeted analysis found no source diagnostics before the known AppData telemetry timestamp access denial. No schema, financial ledger, backup, dependency, or money representation changes were needed. PDF/print/share and variant-aware reports remain open.

### Completed bounded loop: Sale/Purchase payment-method selection (A-08)

Added a shared method selector to Sale and Purchase for Cash, Bank Transfer, Other, and Credit Card. Credit Card was appended after the existing stored enum values (`cash=0`, `bank=1`, `other=2`), so no schema migration or reindexing is needed. User-facing labels are shared across forms, transaction history, and receipt previews. Pending purchases show “No payment yet”; credit-sale rows do not inherit a misleading Cash label from later collections. Existing service logic keeps bank/card payments out of physical cash entries.

The focused payment, sale/purchase form, financial-service, transaction-history, and receipt suites pass **60/60** using in-memory databases. Analyzer reports **0 warnings/errors and 37 info-level lints**; none point to this change. Flutter exits 1 because informational diagnostics are configured. No database schema, generated file, dependency, saved bank-account, or money-representation change was made. No full test run or platform build followed this slice.

### Completed bounded loop: payment forms and daily cash close (A-08/A-10)

Customer collection, supplier payment, and expense forms now load saved choices, validate against the selected sale/supplier where applicable, capture reference/notes/payment method, and call their existing services. The cash screens now read the real physical-cash summary, show dated entries and any saved close, and record the counted drawer amount with notes. Cash closing rejects negative/non-finite counts, rounds amounts consistently, and writes the close and audit row in one transaction. Reclosing a day updates its unique date row and records the prior count rather than attempting an invalid ID-based upsert.

The focused payment, form, service, history, receipt, and cash suites pass **70/70**; the full Flutter suite passes **209/209**. Targeted analysis of the cash workflow reports **No issues found**. `flutter build web --no-pub` passed in 209.1 seconds; localhost `http://127.0.0.1:8080/`, `main.dart.js`, and `sqlite3.wasm` returned HTTP 200 (WASM content type `application/wasm`). The local static server is PID 27788. Widget forms use recording services; service/database behavior uses in-memory fixtures.

### Completed bounded loop: reconciled reports and provider-backed report UI (A-10)

The report detail screen now uses `ReportService` through a date-keyed Riverpod provider instead of sample rows. It supports date-filtered sales, purchases, expenses, physical cash ledger flows, and inventory movements; current-snapshot supplier balances, customer receivables, and stock summaries are labeled as snapshots. Reconciliation tests use an in-memory database, exclude voided and out-of-range transactions, verify payment labels and cash/noncash separation, and check exact-variant movement labels and stock valuation at variant purchase cost. Date selection, loading/error/retry, empty, metrics, and detail rows are functional; placeholder print/export actions were removed.

Report service and widget tests pass **3/3**; the full Flutter suite passes **212/212**. Targeted analysis of all five changed report source/test files reports **No issues found**. Whole-project analysis reports **25 info-level lints and no warning/error diagnostics** (exit 1 because informational lints are enabled). The web build passes in 210.7 seconds; loopback preview PID 25748 serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200 (WASM MIME `application/wasm`).

### Completed bounded loop: live dashboard summary (A-05)

Dashboard totals and activity now come from Riverpod providers backed by saved sales, expenses, the physical cash ledger, supplier purchases/payments, product rows, and transaction history. The overview shows today's nonvoid sales, expected physical cash, supplier due, and today's expenses; stock counts show saved product/unit/low/out-of-stock values. Recent activity links to the saved transaction detail. Loading, retryable error, and empty-activity states are included. Receivables are not expanded on the dashboard while the PRD's §23 versus §§51–58 conflict remains unresolved.

Dashboard data and UI tests pass **18/18**; the full Flutter suite passes **215/215**. Targeted analysis of the dashboard provider/screen/tests reports **No issues found**. Whole-project analysis still reports **25 info-level lints and no warning/error diagnostics** (exit 1 because info diagnostics are enabled). `flutter build web --no-pub` passes in 250.6 seconds; loopback preview PID 25748 serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200 (WASM MIME `application/wasm`).

### Completed bounded loop: confirmed customer-payment void action (A-08/A-14)

Saved transaction details now show a void action only for active customer payments. A confirmation explains that the payment and receipt stay in history while the linked sale balance and any cash movement are reversed. Confirming calls the existing `CustomerPaymentService.voidPayment`; detail, transaction history, dashboard, and report providers are invalidated. Cancel leaves the service untouched. The service's atomic balance/cash/audit semantics remain covered by financial regression tests.

The focused void-widget tests pass **2/2** and the transaction/screen/financial regression run passes **29/29**. The complete suite passes **217/217**. Targeted Dart analysis reports **No issues found**; whole-project Flutter analysis remains at 25 info-level lints with no warnings/errors (exit 1 because info diagnostics are enabled). The final web build passed in **250.1 seconds**. Loopback server PID 25748 serves the current `build/web`; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200, and WASM is `application/wasm`.

The customer/credit scope conflict remains unresolved; this action applies only to existing payment records and adds no receivables policy. Portable backups may include masked bank-account metadata only; full account numbers must be re-entered after restore. Local protection and noncash settlement accounting remain separate work.

### Completed bounded loop: scanner-origin Add-to-Sale (A-07)

The existing sale form now opens the scanner in a sales-selection context. A recognized manual or camera scan returns its product and exact optional variant to that still-mounted form, preserving the current cart. The sale line editor preselects the returned item; normal quantity/price validation and the existing `SaleService` remain in use. Add-to-Sale is hidden in the global scanner and for unknown codes. The result sheet scrolls on small viewports, and successful routed sale submission uses GoRouter dismissal while standalone embedding retains Navigator behavior.

The focused scanner and sale-form suites pass **28/28**; the full Flutter suite passes **219/219**; targeted Flutter analysis of six changed Dart files reports **No issues found**. The web build passes in **249.6 seconds** and the existing loopback preview serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200. Widget tests use an in-memory Drift database and fake scanner platform; physical camera hardware was not tested.

### Completed bounded task: return-workflow requirements audit (A-03/A-06/A-08)

Mission 04 requires safe voiding and exact variant traceability, but does not specify a separate partial-return or refund workflow. `SaleService.voidSale` and `PurchaseService.voidPurchase` reverse stock with each saved line's exact `variantId`, retain the original transaction and receipt rows, and write reversal movements inside Drift transactions. Existing in-memory financial regressions verify that sale and purchase void stock rows keep the non-default variant ID. Do not infer noncash refund settlement behavior.

### Completed bounded task: expense-purpose review (A-03/A-08)

The Expenses screen reads persisted rows through `ExpenseRepository`, replacing sample data and the hard-coded monthly total. It displays saved purpose, category, method, date, optional reference, and void status; the monthly total excludes voided and future-dated rows. A provider regression exercises real repository data in an in-memory Drift database. Focused history/provider/form tests pass **4/4** and targeted analysis reports **No issues found**.

### Completed bounded task: transaction line-item detail (A-09)

Transaction details now load sale/purchase line items through the existing repositories. Sale and purchase detail joins include the exact persisted `ProductVariant`; the screen shows product, variant label, quantity, unit price, and line total with loading, retry, empty, and unavailable-variant states. Repository regressions verify sale and purchase variant joins; widget tests verify both detail types. The focused transaction-detail/history/void group passes **14/14** and targeted analysis reports **No issues found**.

### Next bounded task: transaction search and amount filters (A-09)

Trace the existing `TransactionFilter` fields through repository and screen behavior. Wire text and minimum/maximum amount filtering through the repository-backed history list, validate finite nonnegative bounds and min ≤ max, and preserve type/status/date filters. Add focused tests for matching, invalid bounds, and empty results; do not change accounting or void behavior.

## Historical checkpoints

## Mission 06 premium mobile UI checkpoint (2026-10-16)

The bounded presentation pass is complete. Shared theme/navigation polish and Dashboard, Inventory, and Product list updates are recorded in `UI_REDESIGN_PROGRESS.md`. The browser preview remains live at `http://127.0.0.1:8765`. Focused UI tests pass (15/15); the full suite has 40 passes and the three documented baseline failures. Analyzer output contains only info-level lints. Most business screens remain unwired; this task did not change backend behavior.

## Mission 07 complete audit and repair loop (updated 2026-10-26)

The full audit matrix and issue definitions are in `docs/agent/COMPLETION_AUDIT.md`. The original source status was 1 PASS, 43 PARTIAL, 13 FAIL, 1 BLOCKED. Current status after the transaction screens and reminder-status correction is 1 PASS, 51 PARTIAL, 5 FAIL, 1 BLOCKED across all 58 PRD sections. Do not report completion until every actionable item has evidence and the remaining platform/scope blockers are explicit.

### Completed bounded task: repair verification baseline (A-17)

The Windows SQLite loader and Splash timer teardown are fixed. The expanded full suite passes 65/65 tests; analyzer has zero warnings/errors and 38 info-level lints.

### Completed bounded task: secure admin PIN and route protection (A-01)

Argon2id PIN storage, successful-login legacy migration, throttling, logout, and protected routes are implemented and tested in temporary databases.

### Completed bounded task: first-run setup persistence (A-02)

The wizard now persists business/admin/default receipt/opening-cash/audit data atomically, prevents skipping to the dashboard, and routes successful setup to login. Rollback, duplicate submission, and temporary database reopen cases are covered. Optional logo, opening bank/inventory, and receipt footer/tax fields remain incomplete.

### Completed bounded task: A-08 first financial safety slice

Sale/purchase validation, payment ownership and caps, amount normalization, sale cash reversals, and purchase void protection now have focused in-memory tests. Four unused repository methods that only flipped void flags were removed. The full suite passes 75/75, analyzer has 38 info-only diagnostics, and the web build passes. A-08 remains partial: bank accounting and customer-payment receipt/void behavior need further work, and no money representation change is authorized.

### Completed bounded task: product and stock invariants (A-06)

Added `ProductService` and its provider. Product writes enforce finite nonnegative prices/quantities; optional SKU/barcode identifiers are trimmed and compared case-insensitively. Opening and edited quantities go through the ledger with audit rows in a transaction. Direct quantity and standalone history mutation paths were removed. Eleven focused in-memory tests cover value validation, ledger/audit consistency, rollback, duplicate and concurrent creation, and repository bypass rejection. The full suite passes 86/86, analyzer has 38 info-only diagnostics, and the final web build passed in 105.9 seconds.

Historical limitation at the 2026-10-25 checkpoint: Product/Inventory screens were still unwired. The Inventory tab has since been connected as documented above. No database unique index or migration was added; legacy duplicate identifiers are not audited. A-08 bank accounting and customer-payment receipt/void behavior remain open at that earlier checkpoint.

### Completed bounded task: transaction-history backend (A-09)

`TransactionRepository` now returns unlinked stock movements and standalone cash records without duplicating sale/purchase/expense/payment ledger entries. Sale and purchase rows carry product IDs; product and payment-status filters work with existing date/type/customer/supplier/payment/amount/text filters. `test/transaction_repository_test.dart` passes 3/3. The full suite passes 89/89, full analysis reports 38 info-only diagnostics with no warnings/errors, and the post-A-09 web build passed in 107.2 seconds.

### Completed bounded task: transaction list and detail UI integration (A-03/A-09)

The list and detail screens read repository-backed state. The list supports search, type/status/date selection, loading/empty/error/retry states, and navigation to persisted record details. Six focused widget tests pass. The detail is a persisted summary; full line-item and related-record details remain open.

### Completed bounded task: truthful due-reminder state (A-15)

Reproduced and fixed the defect where due reminders were marked `sent` with no delivery. `getDueReminders` now returns only due scheduled rows and leaves status and `sentAt` unchanged. Two in-memory regression tests pass. No scheduler, manual delivery UI, outstanding-balance refresh, or WhatsApp delivery confirmation exists.

### Historical next bounded task: customer-payment receipts and accounting safety (A-08/A-14)

Review customer-payment receipt creation/void semantics, bank movements, and ledger reconciliation. Preserve atomic Drift writes and reversible history. Add focused tests using only in-memory or temporary databases; do not change REAL/double money representation without an explicit currency-precision decision.

After this, continue unresolved A-08/A-14/A-15 items and complete other workflows in bounded slices. Keep the PRD customer/credit scope conflict explicitly blocked pending product decision.

## Mission 05 web MVP checkpoint (2026-10-16)

The approved offline web target is implemented and running at `http://127.0.0.1:8765` (active Flutter web-server session). The release web build passed; 33 focused tests passed; the IndexedDB smoke test retained data across close/reopen and a page reload, then removed its isolated smoke database. The app loads Setup Business and Backup & Restore in the browser.

Full `flutter test` reports 34 passed and 3 failures: the two backend integrity tests lack `sqlite3.dll` in this runner, and the pre-existing splash smoke test leaves its two-second timer pending. `dart analyze lib test` reports 40 infos and no warnings/errors but exits nonzero after a denied Dart telemetry timestamp update in AppData. See `DEVELOPMENT_STATE.md` for details.

The web MVP uses per-profile IndexedDB, a visible single-tab notice, and version-1 `.wmbak` JSON backups. Manual import/export logic is covered by focused widget/service tests; the browser VFS persistence path is covered by the smoke harness. Most business screens remain intentionally unwired under the approved bounded scope. The workspace still has no Git repository.

## Mission 03 UI checkpoint (2026-10-15)

Loop 1's design-system foundation and Dashboard presentation-only responsive/accessibility correction are implemented; all nine focused UI tests pass. The tests verify production GoRouter shell/scanner paths, all five shell destinations, and Dashboard layout at 320×700, 390×844, and 1024×900, including 2× system text at 390×844. The complete 37-screen inventory, exact files, analyzer/test results, and visual-inspection limitation are recorded in `docs/agent/UI_UX_PLAN.md` and `docs/agent/UI_IMPLEMENTATION_STATUS.md`. No financial feature was newly wired.

The backup-restore P0 has been repaired and verified; the PIN P0 remains open. Loop 2 also remains gated by setup persistence, route protection, and dashboard data readiness. Do not replace the remaining backend safety task with a broad UI pass.

## Mission 04 backup-restore safety checkpoint (2026-10-15)

The P0 restore issue from `docs/agent/BACKEND_AUDIT.md` is repaired in `lib/services/backup_service.dart` and `lib/core/database/app_database_lifecycle.dart`.

- The candidate is staged beside the active database and checked read-only for SQLite integrity, foreign-key violations, supported `user_version`, all Drift tables/columns, and an exact schema signature from a fresh in-memory `AppDatabase` (tables, indexes, triggers, and views). This rejects same-version files that omit primary/unique constraints or add unexpected triggers.
- The active connection is closed before rename; a saved copy supports rollback; the restored database is reopened and checked before success is reported.
- `test/backup_service_test.dart` covers malformed/unsupported files, missing tables/columns/constraints, an unexpected cash deletion trigger, unchanged active data, close/reopen persistence, and rollback after an injected reopen failure. It uses only temporary database and backup files.
- Verification on 2026-10-15: focused restore tests 13/13 pass; backend integrity tests 2/2 pass; full suite 24 pass with the existing Splash pending-timer smoke-test failure; analyzers report only 31 pre-existing info-level lints.
- Backup and restore outcome logs contain only fixed status messages and no file paths or business data. `sqlite3` 2.4.5 was made a direct dependency without changing its version.

