# WM_APP Mission 04 Repair Progress

**Updated:** 2026-12-10
**Overall status:** In progress. Do not report the application or Mission 04 as complete.

## Latest checkpoint: schema v9 numeric database guards (2026-12-10)

Schema v9 adds SQLite triggers to reject nonnumeric/non-finite stored values and enforce established sign rules for product and variant prices/thresholds, sale/purchase totals and lines, payments, expenses, receipts, reminders, and cash/stock ledger rows. Signed ledger movements and enabled negative stock remain valid. This trigger-only migration does not rewrite stored rows or change REAL/double representation.

Numeric guard tests pass **7/7**, report-service regressions pass **4/4**, and the full suite passes **388/388**. Targeted analysis reports **No issues found**; whole-project analysis reports **20 info-level lints** and no warnings/errors. Formatting reports 0 changes, and `git diff --check` exits 0. The web build passes in **211.1s**; localhost serves the shell, JS, and SQLite WASM with HTTP 200 and correct MIME type. Tests use isolated databases; no user business database was used. Existing rows have not been audited or rewritten, and remaining PRD/native/release gaps remain open.

## Previous checkpoint: schema v8 receipt-reference integrity (2026-12-10)

Schema v8 adds SQLite triggers requiring each receipt to reference an existing transaction matching its type and preventing deletion/ID changes of receipt-linked transactions. Sale, purchase, payment, and credit-sale down-payment service writes insert the underlying transaction before creating the receipt, then attach sale/purchase receipt IDs before the existing transaction commits. Receipt-link tests pass **3/3**, receipt-list tests **5/5**, and the full suite then passed **381/381**.

## Latest checkpoint: database-enforced product code uniqueness (2026-11-15)

Schema v7 installs SQLite triggers on fresh databases and upgrades from earlier versions. Triggers enforce trimmed, case-insensitive SKU/barcode uniqueness across products and variants on insert/update while allowing a product row to mirror its own default variant. The migration does not rebuild tables or rewrite legacy rows/history.

Focused trigger tests pass **3/3**, the v1-to-current product migration test passes **1/1**, and native backup tests pass **15/15** with v4 restore compatibility preserved. Targeted analysis reports **No issues found**; the full suite passes **378/378**, format reports **0 changed files**, and `git diff --check` exits 0. The web build passes in **194.8s**; localhost serves the built shell and JavaScript bundle with HTTP 200 and SQLite WASM as `application/wasm`. Test databases are isolated.

## Previous checkpoint: Settings category maintenance and native restore audit (2026-11-15)

Settings now exposes category create/rename/delete through a transactional service. Names are trimmed/validated, all mutations are audited, and deletion is blocked while products reference the category. Successful native staged `.db` restore writes a value-free restore event to the reopened database after lifecycle completion; if that audit insert fails, restore rolls back. Restored bank-account re-entry metadata is updated transactionally.

Category service/widget tests pass **8/8**, native backup tests pass **15/15**, the pre-v7 full Flutter suite passed **375/375**, and targeted analysis reports **No issues found**. The preceding web build and final format/diff check passed. All test data is isolated; no business database was accessed or changed.

## Previous checkpoint: portable backup audit events (2026-11-06)

Portable `.wmbak` export records a value-free backup event after snapshot capture, so the event is not embedded in the file it describes. Restore appends a value-free event in the same Drift transaction as the row replacement. An injected audit-insert failure proves the entire restore rolls back. Native `.db` backup audit coverage, category maintenance, native acceptance, and other PRD gaps remain.

The portable backup suite passes **16/16**, and the complete Flutter suite passes **366/366**. Targeted analysis reports **No issues found**; whole-project analysis exits 1 for **20 info-level lints**, with no warnings/errors. Formatting reports **0 changed files**. The web build passes in **117.2s**; the local app shell, JS bundle, and SQLite WASM return HTTP 200 at `http://127.0.0.1:8899/`. Test data is in-memory; no business data was accessed or changed.

## Previous checkpoint: login/logout audit events (2026-11-06)

Successful PIN logins now write a value-free admin event in the same transaction that clears failed-attempt state. Failed PIN attempts do not create login-success rows, and the audit row contains neither the PIN nor its hash. Legacy credential migration keeps its existing update event and adds the successful-login event. Settings logout records an event and always clears the session; if audit storage fails, it shows a warning.

The auth service suite passes **13/13** and Settings logout tests pass **2/2**. Targeted analysis reports **No issues found**, and Dart format reports **0 changed files**. The preceding product-audit suites pass **17/17** and **28/28**. The subsequent full Flutter suite passes **366/366** after portable backup audit coverage. Category workflow, native acceptance, and other PRD gaps remain open.

## Previous checkpoint: product audit coverage (2026-11-06)

Product creation records a create event whether opening quantity is zero or positive. Product metadata edits record changed field names without copying free-form notes or field values into the audit log. Stock movements retain their separate ledger/audit entries. Product changes and audit writes remain atomic; a failing audit insert rolls back the edit.

The stock invariant suite passes **17/17**; product variant and product management suites pass **28/28**. Targeted analysis reports **No issues found** and formatting reports **0 changed files**. The prior four-shard full suite passed **356/356** before this change; the full suite and web build have not been rerun afterward. Native acceptance and remaining A-16 audit coverage are open.

## Previous checkpoint: receivables, reminders, and PIN audit trail (2026-11-06)

The dashboard now reports total open receivables, due-today and overdue amounts, and customers with balances; its summary header wraps on compact widths. The per-sale receivables report provides status and sale-date filters. Settings persist a customizable reminder template used in manual customer-profile WhatsApp drafts; no automatic send or scheduler exists. A regression in currency placeholder formatting was fixed so the currency token is not duplicated. PIN changes and successful legacy credential upgrades write a value-free admin audit event atomically with the credential update.

All four Flutter test shards pass: **96/96, 97/97, 87/87, and 76/76** (**356 total**); `test/auth_service_test.dart` passes **11/11**. Targeted analysis reports **No issues found**; formatting reports **0 changed files**. `flutter build web --no-pub` passes in **276.1s**; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200 at `http://127.0.0.1:8899/`. Native acceptance remains pending. Tests use in-memory databases; no business data was read or changed.

### Next bounded action

Continue unblocked PRD work; the four-shard test run is green. Rebuild/smoke-check the web target after the latest edits, then perform native build/device acceptance where available. Keep the §23/§50 conflict visible and WhatsApp manual-only; do not change session persistence behavior without a product decision.

### Previous checkpoint: credit-sale entry (2026-11-04)

The Credit Sale placeholder is replaced with a working saved-customer form using the existing exact-variant line editor and atomic `SaleService.createCreditSale`. The form validates discount, amount received, due date for outstanding balances, and saved-bank-account attribution; after save, it refreshes stock, customer, sale, transaction, and receipt providers. WhatsApp reminders remain explicitly user-initiated; no scheduler or automatic delivery is claimed.

The credit-sale widget, cash-sale form, and financial regression suites pass **61/61**; `test/financial_transaction_validation_test.dart` passes **49/49**. Targeted analysis reports **No issues found**. The refreshed web build passes in **218.3s**; the preview at `http://127.0.0.1:8899/` returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`. Full-suite shards 1–3 and native device/build acceptance remain unverified. Fixtures use in-memory databases.

### Previous checkpoint: encrypted portable backups (2026-11-04)

New `.wmbak` exports use an Argon2id-derived key and AES-GCM in format v2. The user-entered passphrase is at least 12 characters and is never stored. The encrypted payload retains the existing validated logical table snapshot; restore remains transactional. Legacy v1 plaintext imports remain supported with a warning before replacement. Native `.db` restore is unchanged.

The portable backup service and screen suites pass **17/17**; targeted analysis reports **No issues found**; formatting reports zero changes; and `git diff --check` exits 0. The web build passed in **242.1s**. The full Flutter suite and native device build were not run. All test databases are in-memory; no business data was accessed.

## Previous checkpoint: financial report/void reconciliation (A-08/A-16, 2026-10-29)

Three in-memory integration regressions reconcile voided cash expense, cash sale, and purchase plus supplier payment with `ReportService`, saved balances, stock, and retained receipt/ledger/audit history. Active expense/sales/purchase reports exclude voided records while cash-flow keeps each outflow and one balancing reversal; supplier due moves `5 → 7 → 0`, and sale stock is restored. The A-16 source/test review found no app-level delete methods for financial-history tables; customer/product/category deletion tests and existing supplier/variant/account tests verify the relevant guards. Portable restore intentionally replaces all rows transactionally; native restore stages the backup and preserves rollback.

The focused financial suite passes **48/48**; targeted analysis reports **No issues found**; formatting reports **0 changed files**; `git diff --check` exits 0; and changed test/docs files have no trailing whitespace. At the user's request, the refreshed full run stopped after shard 0 passed **92/92** and shard 1 was interrupted after 7 tests; shards 1–3 are unverified. The previous full run passed **331/331** before these three integration tests. Sharding avoids the out-of-memory behavior of prior unsharded attempts. No production code, schema, dependency, or business data changed; fixtures use in-memory databases. No web rebuild was needed. Codebase Memory and direct source/test review were used. No restore was run against business data.

### Next action at that checkpoint

Resume the full suite at shard 1 and run shards 1–3 sequentially with the same four-shard settings; shard 0 already passed 92/92. Capture exact shard counts. Then choose a remaining A-08 gap from `COMPLETION_AUDIT.md` without changing the user-approved bank or credit scope. Keep Mission 04 in progress.

## Prior checkpoint: saved receipt PDF/print/share (A-14, 2026-10-27)

The revised A-14 contents/layout plan was approved and implemented from saved `ReceiptData`. Sales and purchases use itemized A4 receipts with exact saved variants and totals; customer/supplier payments use distinct vouchers. The PDF honors saved business/receipt settings, logo when readable, party, dates, payment, notes and void state, with repeated item headers and page numbers. The loaded preview provides Print / Save PDF and Share PDF actions through the existing dependencies. These actions do not write or recalculate receipt data; cancellation and errors remain truthful.

The full Flutter suite passes **309/309**, the three receipt output suites pass **20/20**, targeted analysis reports **No issues found**, formatting reports zero changed files, and the production web build passes in **293.6s**. The local preview at `http://127.0.0.1:9012/` serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200. Native printer/share-sheet behavior is not verified. The workspace runtime does not have Poppler `pdftoppm`, so raster inspection was unavailable. Built-in PDF Helvetica does not cover Urdu or code points above U+00FF; a licensed offline Unicode/RTL font is still needed for those characters. Tests use in-memory databases and external share destinations are injected rather than invoked.

### Next bounded action

Continue A-08 financial reconciliation by selecting one concrete remaining discrepancy from `COMPLETION_AUDIT.md`. Keep bank references as attribution only and do not resolve the PRD credit/receivables conflict by assumption. Mission 04 remains active and incomplete.

## Prior checkpoint: provider-backed Inventory tab (A-03/A-06, 2026-10-27)

The Inventory tab now loads saved product rows, derives product/unit/low-stock/out-of-stock counts, and supports name/brand/model/SKU/barcode search, category selection, and quantity-based stock-status filters. Cards show saved identifiers, category, price, quantity, and status, then navigate with the real product ID. Loading, error/retry, no-products, and no-match states are explicit. The clear-filter action resets the visible search controller as well as filter state. Natural-height empty states remain scrollable and do not clip actions on compact layouts or with enlarged text.

Focused inventory tests pass **3/3**, responsive design tests pass **16/16**, targeted `dart analyze` reports **No issues found**, and the full Flutter suite passes **294/294**. Test data uses provider overrides; no business database was opened. No schema, dependency, financial calculation, or money-representation change was made. `flutter build web --no-pub` passes in **319.9s**; the preview at `http://127.0.0.1:9012/` returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`. Native-device verification remains unperformed.

## Historical repair notes

### Completed bounded loop: A-07 scanner lookup/navigation

### Changes

- Added Riverpod family providers for product lookup and product/history reads.
- Replaced scanner Manual Entry no-op with barcode/SKU lookup, input validation, recoverable errors, and product/not-found results.
- Routed camera detections through the same lookup path with an in-flight duplicate guard and camera pause/resume handling.
- Added View Product, Stock In, Stock Out, and Edit Product navigation for a recognized product; added Scan Again and Add Product with URL-encoded barcode prefill for an unknown code.
- Replaced hardcoded product details and stock history with provider-backed values and honest loading/error/empty states.
- Added a fake-platform scanner widget suite and a separate in-memory repository lookup test.

### Verification

- Focused scanner suite passed 9/9.
- Full `flutter test --no-pub --reporter expanded`: **106/106 passed**.
- Full `flutter analyze --no-pub lib test` reported 38 info-level lint diagnostics and no warning/error diagnostics. Flutter 3.24.5 returned exit 1 because it counts infos as findings. Targeted analysis on all eight changed Dart files reported **No issues found**.
- Dart formatting reported 0 changed files on the final check; process exit 1 came from denied access to `C:\Users\DEEL\AppData\Roaming\.dart-tool\dart-flutter-telemetry-session.json`.
- `flutter build web --no-pub` passed in 145.9 seconds; the compiled app is served at `http://127.0.0.1:8765/` and returned HTTP 200.
- Physical mobile camera/device verification was not performed.

## Earlier remaining-gap snapshot (superseded by the current checkpoint and NEXT_TASK.md)

- Standalone partial returns are not specified; sale/purchase voids already reverse exact variants. Report movement and valuation rows are variant-labeled.
- Transaction history now exposes text search and inclusive minimum/maximum amount filters; bounds are validated before applying. The repository supports product filtering, but the UI still lacks a product selector.
- Reusable bank-account protection and bank/card settlement accounting.
- Settings workflows; expense capture and review now use persisted records.
- The PRD §23 / §§51–58 customer-credit scope decision and broader release acceptance.

## Earlier next steps (superseded; see NEXT_TASK.md)

1. Wire transaction text and amount filters through the repository-backed list (A-09); preserve existing type/status/date filters and transaction/void semantics.
2. Keep standalone returns/refunds out until a product decision defines their scope and cash/card/bank treatment. Existing full sale/purchase voids already create atomic, exact-variant return movements and retain history.
3. Continue saved-account storage only after device-local protection is defined; keep noncash settlement separate from physical cash. Resolve the §23 versus §§51–58 customer-credit scope before receivables release work.

## Completed loop: default-variant migration and transactional links (2026-10-27)

- Schema version 3 introduces `ProductVariants` with one deterministic default row per legacy product. v1-to-v2 mobile-field migration still runs before v2-to-v3 variant creation and history backfill.
- Sale items, purchase items, and stock transactions gain nullable variant references. Existing rows are backfilled; product, transaction, receipt, and ledger IDs are preserved.
- Product repository writes create/synchronize default variant metadata. `Ledger.moveStock` updates one variant, recalculates the parent aggregate in the same transaction, and records the variant ID. Sale/purchase voids reverse the same variant.
- Portable backup tests now include variant data and stock history linkage. Added migration, stock ownership/aggregate, and transaction reversal regressions.
- Drift generation passed (249 outputs); the full Flutter suite passed 122/122, targeted Dart analysis found no issues, and `flutter build web --no-pub` passed in 227.4 seconds. The local preview at `http://127.0.0.1:8765/` returned HTTP 200. Tests used only in-memory or temporary databases.
- Variant add/edit/select UI, scanning a non-default variant barcode, and variant labels in receipts/reports are left for the next loop.

## Completed loop: multiple-variant management (2026-10-27)

- Product Details lists variants and supports add/edit. Default variants cannot be removed; an additional variant can be removed only with zero stock and no stock, sale, or purchase history. Existing history is never deleted.
- Variant metadata and SKU/barcode values are normalized and validated across product and variant records. Editing the default variant updates the mirrored catalog fields without changing stock. General Product variants use SKU/barcode identifiers; phone variants may use RAM/storage/color.
- Variant opening quantities are created at zero and any requested opening stock is recorded with `Ledger.moveStock` in the same transaction; the product aggregate and audit entry commit or roll back together.
- Added nine in-memory service tests and three Product Details widget tests. Focused suites pass 9/9 and 15/15; the full suite passes 134/134. Targeted analysis reports no issues; the Dart CLI then reports the known denied AppData telemetry timestamp update.
- Final `flutter build web --no-pub` passed in 224.4 seconds; `http://127.0.0.1:8765/` returned HTTP 200. No business database was used.
- The stock-form task recommended at that checkpoint is completed in the subsequent loop below. Sales/purchases, non-default scanner matching, returns, receipts, and report labels still need selected-variant wiring.

## Completed bounded loop: variant-aware stock workflows (2026-10-27)

- Added a shared provider-backed product/variant selector with route preselection, default-variant selection, retryable loading failures, empty states, and selected-variant stock and purchase-price display.
- Stock In uses `InventoryService.moveStock` with a positive delta, selected variant ID, selected-variant purchase price by default, and optional price/note. Stock Out uses a negative delta, selected variant ID, and blocks quantities above that variant's available stock before service submission.
- Stock Adjustment now requires a reason, direction, positive finite quantity, selected product and variant, then calls `StockAdjustmentService.adjustStock`. The service retains final authority for configured negative-stock behavior and performs the ledger movement plus audit in one transaction.
- Product Details history resolves `variantId` to readable phone specs or SKU/barcode text while preserving date, reason, and quantity. Unknown historical links display “Variant info unavailable”; null legacy links display “Variant not recorded.”
- Successful movements invalidate product list/detail, variant, stock-history, and transaction-history providers. Forms block repeat submissions while saving and preserve the entered form after service errors.
- Added eight widget tests for form arguments, validation, loading errors, service errors, and variant history; added a service-level variant adjustment test for ledger ID, audit, and parent aggregate. Scanner route coverage now checks the product ID passed into the real Stock In screen after the raw-ID placeholder was removed.
- Focused stock-form suite: 9/9 passed; stock-invariant suite: 14/14 passed; scanner suite: 9/9 passed; final full Flutter suite: **144/144 passed**. Tests used in-memory/temporary data only.
- Targeted analysis reported two informational test-helper style hints and no warnings/errors. No schema, generated code, dependency, money representation, or business-data changes were part of this loop. No platform build was run.
- Next: add exact variant selection to sales line items, then purchases.

## Completed bounded loop: variant-aware cash sales (2026-10-27)

- Replaced the hardcoded Create Sale placeholder with a multi-line cash sale flow. Each line selects a product and exact variant, defaults to that variant's selling price, and carries the exact `variantId` into `LineItemInput`; lines can be added and removed.
- Totals round line amounts with the existing `roundMoney` helper. Quantity and unit price must be finite and positive; discounts must be finite, nonnegative, and less than subtotal under the existing transaction validator's zero-total restriction. Optional notes are passed through; payment remains cash-only.
- Submission calls the existing `SaleService.createCashSale` once, guards repeat taps, preserves the cart and displays the service error on failure, and invalidates product list/detail, variant, stock-history, and transaction-history providers after success. Existing service transaction and ledger/void behavior were reused without service, schema, or generated-code changes.
- Added nine in-memory widget tests covering exact non-default variant IDs, selling-price defaults, multi-line add/remove, totals/discount/notes, empty cart, invalid quantity/price/discount, service-error retention, and repeat-submit guarding. Existing sale/void regression passed 1/1.
- Focused cash-sale widget tests: **9/9 passed**; targeted analysis of four changed Dart/test files: **No issues found**; full Flutter suite: **153/153 passed**. Tests used only in-memory or temporary database fixtures. No platform build was run.
- Credit/receivables and scanner-origin Add-to-Sale remain excluded. The next bounded task is variant-aware purchase lines.

## Completed bounded loop: variant-aware purchase entry (2026-10-27)

- Create Purchase loads saved suppliers and products and supports multiple exact-variant lines. Blank purchase price defaults from the selected variant; quantity, price, discount, and paid/partial/pending payment inputs are validated.
- Purchase creation calls the existing PurchaseService, which keeps receipt, variant-linked purchase item, stock-ledger, cash, and audit writes atomic. Submitted values are snapshotted; edits and route dismissal are blocked until the transaction completes.
- The form remains cash-only because bank/card accounting effects and saved accounts are separate unresolved work. No service, schema, dependency, or money-representation changes were made.
- Focused purchase widget tests pass 14/14; the existing non-default purchase/void service regression passes 1/1; the full suite passes **167/167**. Targeted analysis of the three changed Dart/test files found no issues; format check changed 0 files. No platform build was run.
- The next bounded task at that checkpoint was non-default scanner variant matching; it is completed in the following section.

## Completed bounded loop: non-default scanner variant matching (2026-10-27)

- Scanner/manual lookup now checks variant barcode and SKU first, case-insensitively, trimming both entered and stored identifiers to support legacy rows with surrounding whitespace. Product-level lookup remains the fallback.
- A matched result displays the exact variant label, SKU/barcode, quantity, and selling price. Scanner Stock In/Out actions carry the matched variant ID through GoRouter and initialize the corresponding selector to that variant.
- Editing the lookup text clears the previous result and actions. Search generations prevent late responses from restoring an old result, and each new search invalidates its cached provider value so repeated scans show current stock/catalog state.
- Sixteen scanner/provider tests pass, including padded stored identifiers, product fallback, exact Stock In/Out selection, clearing old actions, repeated-search refresh, and ignoring stale responses. Targeted analysis found no issues; the full Flutter suite passes **174/174**. Tests use in-memory fixtures only.
- Dart format reported 0 changed files on the final check; the Dart CLI still emitted the existing AppData telemetry timestamp access-denied diagnostic. `git diff --check` passed. No service/schema/generated-code/dependency or money-representation changes were made, and no platform build was run.
- At this checkpoint the next A-08/A-14 task was customer-payment receipt/void behavior; both are completed in the following bounded slices. Scanner-origin Add-to-Sale, returns, receipt/report variant labels, and payment-method/accounting work remain separate; physical camera hardware remains unverified.

## Completed bounded slice: customer collection receipts (2026-10-27)

- `CustomerPaymentService.recordPayment` now creates a `ReceiptType.customerPayment` receipt linked to the generated payment ID inside the existing transaction. Receipt total uses the normalized payment amount; `ReceiptService` resolves the saved customer, notes, and payment method.
- A temporary-database test verifies the receipt link, rounded amount, `CP-` number prefix, receipt data, bank payment method, and absence of cash-ledger entries for the noncash method. The test failed before the service change and passes afterward.
- The customer collection receipt test passes 1/1; the full financial validation file passes **12/12**; targeted analysis reports no issues; the full Flutter suite passes **175/175**. Read-only review found no issues. No schema/generated-code/dependency/money changes or platform build were needed.
- This receipt-only checkpoint was followed by the schema v4 customer-payment void lifecycle below.

## Completed bounded slice: customer-payment void lifecycle (2026-10-27)

- Schema v4 adds `CustomerPayments.isVoided` and marks collections tied to already-voided sales. New credit-sale down payments receive linked `CP-` receipts and payment-ID cash references.
- `CustomerPaymentService.voidPayment` is transactional and idempotent. It retains/marks payment history, restores the active credit sale with normalized money, reverses linked physical cash, and appends an audit record. Legacy sale-ID down-payment cash references and positive sub-cent collection rows are handled.
- Sale void marks linked payments voided. Receipt data and transaction history show the void state; total-received excludes voided rows. History keeps referenced opening cash while excluding linked cash reversals. Portable backups retain the flag and receipt link.
- Full Flutter suite: **183/183 passed**. Focused financial 18/18, transaction history 3/3, migration 2/2, and portable backup 6/6. Targeted analysis reported no issues, followed by the known AppData telemetry access-denied diagnostic. `git diff --check` passed. Final read-only review found no remaining concrete issues.
- No platform build was run after schema v4; the prior preview predates these latest changes. Next: payment-method/noncash accounting, then saved-account protection, ledger/report reconciliation, and the remaining UI workflows.

## Completed bounded loop: saved receipt preview and variant identity (2026-10-27)

- Replaced the hardcoded sample receipt preview with data from `receiptDataProvider`, backed by `ReceiptService.getReceiptData(receiptId)`. The screen shows saved business info, receipt number/date/type, party, item lines, exact variant label, subtotal/discount/total, paid/balance, method, notes, and void state; receipt settings control business details and optional header/footer.
- ReceiptService joins sale and purchase items to their persisted ProductVariant and passes the linked variant to the presentation model. Loading, retryable error, and not-found states are explicit. Review identified mutable historical variant labels; both default- and non-default-variant edit paths now reject changes to RAM/storage/color/SKU/barcode after stock/sale/purchase history exists, while keeping prices and minimum stock editable. No schema, financial ledger, backup, or money representation changes were made.
- A red regression reproduced the historical-label issue. The combined stock-invariant, variant metadata, and receipt suites pass **30/30**; the full Flutter suite passes **190/190** after the review fix. Targeted analysis reports no source diagnostics before the known external AppData telemetry access-denied message. Formatting found no edits. `git diff --check` passed.
- `flutter build web --no-pub` passed in 191.8 seconds after this screen update; the local preview at `http://127.0.0.1:8080/` returns HTTP 200. PDF/print/share output and variant-aware reporting remain open.

## Completed bounded loop: product catalog persistence and mobile fields (A-06/A-07)

### Changes

- Add Product now preserves a scanner-prefilled barcode, validates name/prices/quantity/minimum stock, loads saved category/supplier choices, and calls `ProductService.create`.
- Edit Product loads the selected repository record and calls `ProductService.update`; changed quantity still flows through the existing ledger-backed service.
- The product list now reads saved products, supports name/SKU/barcode search, and presents loading, error/retry, and empty states instead of illustrative sample rows.
- Added an additive Drift schema v1-to-v2 migration for product type and optional brand/model/RAM/storage/color. Legacy rows default to General and keep their existing values; sale, purchase, receipt, cash, and stock-ledger tables are unchanged.
- Add/Edit conditionally captures optional phone fields; Product Details displays them. The repository trims optional specs and includes brand/model in search.
- Added widget/service coverage for general/mobile create, edit field restoration, detail display, validation, search/empty presentation, repository persistence, and scanner-to-add route compatibility. Existing A-06 in-memory service tests cover duplicate identifiers, stock ledger writes, audits, rollback and concurrent creation.
- Documented the normalized variant architecture and later migration in `docs/superpowers/plans/2026-10-27-mobile-product-fields.md`; the variant table and transaction links remain a separate migration.

### Verification

- Product form/migration tests passed **13/13**; product/scanner/design integration tests passed **31/31**.
- Full `flutter test --no-pub --reporter expanded` passed **119/119**. Portable backup tests verify mobile metadata export/restore; the future-schema fixture derives its version from the current database.
- Targeted Flutter analysis on **15 changed product/schema/scanner/design/backup test files** reported **No issues found**.
- `flutter build web --no-pub` passed in 103.0 seconds. Local server PID 1320 serves `http://127.0.0.1:8765/`; GET returned **HTTP 200**.
- Formatting wrote touched files; the CLI then reported an access-denied telemetry timestamp update in the user's AppData.
- Variants, variant-aware stock/purchase/sale/returns/reports, stock-form persistence, and Add-to-Sale are still not implemented.

## Completed bounded loop: Sale/Purchase payment-method selection (2026-10-27)

- Added a shared selector for Cash, Bank Transfer, Other, and Credit Card to Sale and Purchase. Credit Card was appended as PaymentMethod index 3; existing persisted indexes 0–2 remain unchanged and no schema migration was required.
- Sale/Purchase services receive the selected method. Existing ledger boundaries continue to create cash entries only for Cash; in-memory service tests cover sale, purchase, customer collection, supplier payment, and expense methods without physical-cash entries for bank/card.
- Transaction history and receipt previews use the shared labels. Pending purchases show “No payment yet”; credit-sale history does not attribute later customer collections to the sale row's default method.
- Test-first regressions exposed the missing enum/form fields and the misleading pending-payment state. Focused payment, sale/purchase form, financial-service, transaction-history, and receipt suites pass **60/60**. `flutter analyze --no-pub` reports no warnings/errors and 37 informational lints, none in the changed files; its exit code is 1 due to info diagnostics.
- Flutter needed access to its SDK cache lock outside the workspace to execute tests/analyzer. No business database, schema, generated code, dependency, bank-account secret, or money representation was changed. No full test-suite run or platform build followed this slice.
- Next: method selection for customer collections, supplier payments, and expenses; then separate card/bank accounting and report reconciliation. Reusable saved-account behavior remains gated on the pending backup-portability decision.

## Completed bounded loop: payment forms and daily cash close (2026-10-27)

- Customer collection now loads the customer's open credit sales and available balance, allocates a selected sale, validates the amount against that sale, and records method/reference/notes through `CustomerPaymentService`. Supplier payment loads current suppliers and balances and prevents a form amount above the selected balance before calling `SupplierPaymentService`. Expense entry records category, amount, purpose, selected method, and reference through `ExpenseService`. All three expose loading/error/retry or empty states and guard duplicate submission.
- Daily Cash now renders `CashService` output for a selected date, including opening balance, cash sales/collections, other income, cash purchases, supplier payments, expenses, withdrawals, adjustments, expected close, actual close, variance, and saved cash entries. The close form uses the same date and summary, validates a finite nonnegative count, displays the live variance, and persists the count and optional notes.
- Cash close rounds the count and expected balance with the existing two-decimal helper. Closing-row and audit writes run in one Drift transaction; an injected audit failure proves rollback. Reclosing a date explicitly updates the existing unique date row and logs prior values as an audit update. A regression exposed that the old `insertOnConflictUpdate` only targeted the new row ID and failed on the unique `business_date`; that path is removed.
- New customer/supplier/expense and cash-screen tests plus existing payment/sale/purchase/transaction/receipt regressions pass **70/70**. Full `flutter test --no-pub --reporter expanded` passes **209/209**. Targeted Flutter analysis across the cash provider/screens/service/router/tests reports **No issues found**.
- `flutter build web --no-pub` passed in 209.1 seconds. Loopback server PID 27788 serves the new build at `http://127.0.0.1:8080/`; `/`, `/main.dart.js`, and `/sqlite3.wasm` each return HTTP 200, with the WASM MIME type `application/wasm`. No native Android/iOS build was run.
- Next: reconcile report totals against temporary database transactions and replace report-detail sample data with real date-filtered provider data. Keep noncash totals distinct from cash and unsettled card amounts distinct from bank balances. Saved account numbers remain gated on the unresolved backup portability/protection choice; PRD §23 versus §§51–58 remains blocked.

## Completed bounded loop: reconciled reports and provider-backed report UI (2026-10-27)

- Replaced report-detail sample rows with `ReportService` data via a date-keyed Riverpod provider. The screen now supports a selectable date range, current-snapshot labels, metrics, detail rows, and loading/error/retry/empty states; placeholder print/export actions were removed.
- Sales, purchases, expenses, physical cash flows, and stock movements use date-filtered saved rows. Cash flow reads only physical `cashEntries`; it does not infer bank balances from bank/card turnover. Supplier/customer balance and stock reports are explicitly current snapshots. Inventory value uses variant purchase cost when available, with the existing product purchase price fallback.
- In-memory reconciliation tests check date/void filtering, amounts and methods, cash/noncash separation, current supplier/customer balances, variant movement labels, and variant-aware stock value. The report service/widget suites pass **3/3**, the full Flutter suite passes **212/212**, and targeted analysis of five report files reports **No issues found**.
- Whole-project `flutter analyze --no-pub` reports 25 info-level lints with no warning/error diagnostics and exits 1 because informational lints are enabled. `git diff --check` passed.
- `flutter build web --no-pub` passed in 210.7 seconds. Loopback server PID 25748 returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`; the WASM response is `application/wasm`.
- A-10 is still partial: customer receivable per-sale/status/date filtering and additional export/print behavior remain. The next bounded task is to replace dashboard sample values with live service/provider data (A-05), preserving the accounting distinction between physical cash and noncash turnover.

## Completed bounded loop: live dashboard summary (2026-10-27)

- Replaced dashboard placeholder totals and empty activity with `dashboardSummaryProvider`, which composes existing report, cash, product, and transaction providers/services. The overview shows today's nonvoid sales, expected cash from the physical cash ledger, current supplier due, and today's expenses. Stock counts use saved product aggregates; recent activity shows the latest saved transaction rows and opens their detail.
- The dashboard keeps quick actions available while data loads and shows loading, retryable error, and honest no-activity states. It does not show a receivable summary while the PRD's customer/credit scope conflict is unresolved.
- An in-memory provider test reconciles cash and bank sales against physical cash entries, excludes a voided sale, verifies expenses/supplier payable/stock counts, and checks recent activity. A second test proves dashboard refresh after transaction-history invalidation. The dashboard provider/UI suite passes **18/18**; full suite passes **215/215**; targeted analysis of four dashboard source/test files reports **No issues found**.
- Whole-project analyzer reports 25 info-level lints, no warnings/errors, and exits 1 because informational diagnostics are enabled. `git diff --check` passed.
- `flutter build web --no-pub` passed in 250.6 seconds. Loopback server PID 25748 returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`; WASM is `application/wasm`.
- The user decided portable backups may include masked bank-account metadata only; full account numbers must be re-entered after restore. Device-local protection and bank/card settlement are still open. The next bounded slice is a confirmation-gated customer-payment void action using the existing history-preserving service.

## Completed bounded loop: confirmed customer-payment void UI (2026-10-27)

- Saved transaction details expose a void action only for active customer-payment rows. The confirmation explains history retention and reversal of the linked sale balance/cash entry; cancel performs no mutation.
- Confirming calls the existing `CustomerPaymentService.voidPayment` and invalidates the detail, transaction history, dashboard, and report providers. The service remains the sole owner of balance restoration, linked cash reversal, idempotence, and audit writes.
- Focused widget tests pass **2/2** for confirmation and cancellation. Transaction detail, transaction screens, and financial service regressions pass **29/29**. The full Flutter suite passes **217/217**. Targeted analysis reports no issues for the changed Dart files; whole-project analysis reports 25 info-level lints with no warnings/errors and exits 1 because those infos are enabled. `git diff --check` passes.
- `flutter build web --no-pub` passed in **250.1 seconds**. Existing loopback server PID 25748 serves the updated `build/web` at `http://127.0.0.1:8080/`; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200, and WASM is served as `application/wasm`.
- Next: implement scanner-origin Add-to-Sale with exact product/variant selection. Bank/card settlement, device-local protection for saved accounts, returns, and the PRD customer/credit conflict remain open.

## Completed bounded loop: scanner-origin Add-to-Sale (2026-10-27)

- The sale form opens the scanner with a sales-selection route flag. A recognized manual or camera lookup returns the product and exact optional variant to the still-mounted sale form, preserving the existing cart. The editor preselects the item and leaves quantity/price validation and the existing `SaleService` unchanged.
- Add-to-Sale is available only in the sales-origin scanner; global and unknown scans do not expose it. The result sheet scrolls on shorter viewports. Successful sale submission uses GoRouter route dismissal when hosted by GoRouter and retains Navigator dismissal for standalone embedding.
- Scanner/sale focused suites pass **28/28**; the full suite passes **219/219**; targeted Flutter analysis of six changed Dart files reports **No issues found**. The web build passed in **249.6 seconds** and localhost `http://127.0.0.1:8080/` plus `/main.dart.js` and `/sqlite3.wasm` returned HTTP 200.
- Camera events are verified with a fake platform only; physical hardware/permissions remain unverified. Tests use an in-memory Drift database. No schema, service, ledger, dependency, or money-representation changes were made.
- Next: add exact-variant sale/purchase line-item detail to transaction history. Bank/card settlement, saved-account local protection, and the §23/§§51–58 scope decision remain open.

## Completed bounded loop: return requirements audit and expense-purpose review (2026-10-27)

- Mission 04 requires exact variant traceability for returns/reversals and safe voiding, but defines no standalone partial-return or refund workflow. `SaleService.voidSale` and `PurchaseService.voidPurchase` write return stock movements with each saved line's variant ID inside atomic transactions and retain source transaction/receipt history. Existing in-memory financial regression covers non-default variant IDs. No refund accounting policy was inferred.
- Replaced the Expenses screen's sample rows and fixed total with `ExpenseRepository`-backed history. The UI shows saved purpose, category, payment method, date, optional reference, and void status. Current-month totals exclude voided rows and future-dated entries. Add Expense invalidates the history provider after successful save.
- Focused expense history/provider/form tests pass **4/4**, including real provider reads from an in-memory Drift database. Targeted Flutter analysis of five changed Dart files reports **No issues found**. No schema, generated code, dependency, money representation, or financial service changes were made.
- Next: add exact-variant sale/purchase line-item details to transaction history; keep customer-credit and saved-account/noncash settlement decisions open.

## Completed bounded loop: sale/purchase transaction line-item detail (2026-10-27)

- Sale and purchase repository detail queries now join each line's saved `ProductVariant` and expose it through `LineItemView`; source sale/purchase rows, amounts, ledgers, receipts, and schema are unchanged.
- Transaction detail screens load sale/purchase lines through the repository providers and show product name, stable variant label, quantity, unit price, and line total. Non-line-item transactions keep the existing presentation. Loading, retry, empty, and missing-variant states are explicit.
- Repository tests verify exact variant joins for sale and purchase; widget tests verify both detail screens. The focused transaction line-item, transaction screen, and payment-void group passes **14/14**. Targeted Flutter analysis across 12 changed Dart files reports **No issues found**. No schema or dependency change was needed.
- Next: expose product selection in the transaction filter dialog using the existing product filter path.

## Completed bounded loop: transaction text and amount filters (A-09)

- The transaction filter dialog now exposes minimum and maximum amount inputs alongside its existing type, status, and date controls. Applying requires finite, nonnegative amounts and rejects a maximum below the minimum. Clear removes the filter bounds while retaining the current text search, matching the existing clear behavior.
- The existing transaction screen search already flowed through the repository filter. Repository code already applied case-insensitive text matching and inclusive amount bounds; this loop adds direct repository regression coverage and UI access without changing query or accounting semantics.
- Widget coverage verifies amount filtering and clearing; a validation test verifies reversed bounds remain unapplied. A temporary in-memory repository test verifies case-insensitive text search and inclusive minimum/maximum endpoints.
- Transaction screen tests pass **10/10**; transaction repository tests pass **4/4**; targeted analysis of the changed screen and both test files reports **No issues found**. The latest full suite remains **219/219** from before this focused loop. A fresh Flutter debug web preview at `http://127.0.0.1:9002/` serves the app shell, `main.dart.js`, and `sqlite3.wasm` with HTTP 200. No release/native build, database migration, dependency, financial service, or money representation change was made.
- Next: implement the approved bank-transfer account workflow with local protection for full account numbers and masked metadata in portable backups; keep noncash settlement separate from physical cash.

## Completed bounded loop: transaction product filter (A-09)

- Converted the transaction filter dialog to read the saved catalog through `productListProvider` and expose product selection alongside type, status, date, and amount fields. Applying passes `productId` through the existing `TransactionFilter` to the existing repository behavior.
- The selector offers a retry action on provider error and keeps an existing selected ID representable if it is absent from the current catalog. Clear removes the product selection and amount bounds while keeping the pre-existing text-search behavior.
- A widget test proves product and amount criteria combine and Clear restores all rows. The new test was observed failing because the picker key was absent, then passed after implementation. Full `flutter test --no-pub --reporter expanded`: **230/230 passed**. Targeted analysis of the transaction screen and its widget/repository tests reports **No issues found**.
- The active debug web preview at `http://127.0.0.1:9002/` returned HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm` after the filter changes. No database schema, financial service, dependency, or money-representation changes were made.
- Next: implement reusable bank-transfer accounts per Mission 04 Phase 6 and the user's masked-metadata backup decision, preserving cash/noncash accounting boundaries.

## Completed bounded loop: saved bank-account vault and restore safety (A-08, 2026-10-27)

- Schema v5 adds `bank_accounts` with bank name, account holder, masked last-four identifier, optional nickname/branch, re-entry status, and timestamps. It has no raw account-number column. `BankAccountService` validates identifiers and stores full values in an injectable `flutter_secure_storage` adapter. Settings supports add/edit/re-enter, masked list rows, and confirmed removal; failed secure writes leave a visible re-entry state.
- Portable backup export contains only masked metadata. Import forces every account to require re-entry and remains compatible with schema-v4 `.wmbak` snapshots. Native restore validates and upgrades v4 candidates in a temporary copy, then marks restored accounts for re-entry after the lifecycle reopens. The active database remains protected by the existing staged replacement/rollback flow.
- Focused bank-account, migration, portable-backup, and native-backup suites pass **31/31**. Targeted analysis reports no issues. The current preview at `http://127.0.0.1:9002/` was not rebuilt or smoke-tested against the new secure-storage web plugin. No native app build was run.
- The post-change full-suite attempt reached 221 passing tests, then surfaced two old tests expecting schema v4 and a provider-suite timeout. Both migration expectations were updated to v5; the provider suite passes in isolation. The full suite needs a fresh run; the pre-change full suite passed **230/230**.
- Next: add searchable saved-account selection and persist account references in Bank Transfer forms. Keep cash separate. Bank/card settlement timing and balance posting still need a user decision before adding a settlement ledger.

## Completed bounded loop: Bank Transfer account references (A-08, 2026-10-27)

- Schema v6 adds nullable restricted references from sales, purchases, customer payments, supplier payments, and expenses to saved account metadata. Portable schema-v4/v5 backups remain supported; native candidates migrate in a temporary staged copy. Restore requires saved account identifiers to be entered again.
- The existing functional sale, purchase, customer-payment, supplier-payment, and expense forms provide a searchable masked account picker. Services validate the selected row and readiness within their existing Drift transaction, then persist the account reference. Referenced accounts cannot be removed, and voids retain transaction attribution.
- The user decided to record the chosen account only, with no bank-balance or physical-cash changes. Credit-sale down-payment service supports an account reference, but its screen remains a placeholder under the earlier bounded-scope decision.
- Focused tests pass **75/75**; full Flutter suite passes **251/251**; targeted analysis reports **No issues found**; whole-project analysis reports only 26 info-level diagnostics; `git diff --check` is clean.
- Next: rebuild and smoke-test the local web preview against schema v6, then continue the remaining Mission 04 audit items.

## Completed bounded loop: supplier management (A-03, 2026-10-27)

- Replaced the static supplier list, add/edit form, and detail mock with provider-backed workflows using existing Drift records. Search covers name, phone, and email; details show computed outstanding balance, active purchase total, and purchase history with voided records retained visibly.
- Added `SupplierService` for required-name validation and transactional audit entries. Existing repository protection still blocks deletion after any purchase/payment history; history-free deletion unlinks products and records the deletion in the same transaction. Corrected the supplier edit route and refresh supplier summary after purchase/payment forms.
- Focused run passed **30/30** across supplier service and screen tests plus purchase and supplier-payment regression suites. Changed-file analysis reports **No issues found**; `git diff --check` exits 0. `flutter build web --no-pub` passes in **241.1s**, and the current local preview returns HTTP 200 for the app shell, `main.dart.js`, and `sqlite3.wasm`. No schema or dependency changed. The full Flutter suite was not rerun for this loop.
- Next: receipt history (A-03/A-14), completed in the following bounded loop.

## Completed bounded loop: receipt history (A-03/A-14, 2026-10-27)

- Replaced the hard-coded receipt list and inert filter button with saved rows from `ReceiptRepository`, a Drift watch query, and an auto-disposed Riverpod stream provider. Search filters receipt numbers case-insensitively; rows show saved date, receipt type, and total, and navigate with the saved receipt ID.
- Added distinct loading, empty, no-match, error, and retry states. Five in-memory receipt-list widget tests cover newest-first order, saved-ID navigation, search, live updates, empty state, and error retry. The existing receipt preview suite also passes 5/5.
- Changed-file analysis reports **No issues found**, Dart formatting is clean, and `git diff --check` exits 0. No schema, dependency, receipt-generation, numbering, or financial behavior changed. `flutter build web --no-pub` passed in 211.5s; the localhost app shell, `main.dart.js`, and SQLite WASM return HTTP 200 at `http://127.0.0.1:9010/`.
- Next: make splash startup tests deterministic (A-04), including setup/login routing, storage failure/retry, and disposal.

## Completed bounded loop: splash startup stability (A-04, 2026-10-27)

- Made the splash minimum display duration injectable while preserving its two-second production default and existing timer cancellation.
- Five tests pass for the production default, incomplete setup to setup, completed setup/admin to login, completed setup/no-admin to setup, and disposal before the delay. Storage failure/retry passes 1/1; the app smoke test passes 1/1. All tests use repository fakes and no business database.
- Targeted analysis reports no warnings/errors and eight existing info-level const-style diagnostics in the unchanged splash layout. Formatting and `git diff --check` pass. Web build succeeds in 226.4s; the local shell, `main.dart.js`, and `sqlite3.wasm` return HTTP 200.
- Next: wire `PurchaseListScreen` to persisted purchase history and the existing transaction detail route (A-03).

## Completed bounded loop: purchase history list (A-03, 2026-10-27)

- Replaced the five sample purchase rows with a live Drift join between purchases and suppliers, exposed through an auto-disposed Riverpod stream provider.
- The list shows saved supplier/date/total/payment status, retains voided rows visibly, searches supplier names and notes case-insensitively, and navigates with the saved purchase ID. Loading, empty, no-match, retryable error, and create-action states are covered.
- Five in-memory list tests pass; purchase form tests pass 16/16 and purchase detail variant tests pass 2/2. Targeted analysis reports **No issues found**, formatting is clean, and `git diff --check` exits 0. `flutter build web --no-pub` passed in 254.5s; the local shell, `main.dart.js`, and `sqlite3.wasm` return HTTP 200.
- Next: wire the sales list to saved sales while keeping the Credit Sale feature scope blocked by the PRD conflict (A-03/A-08/A-19).

## Completed bounded loop: sales history list (A-03/A-08, 2026-10-27)

- Replaced static cash/credit samples with a Drift watch query joining saved sales to optional customer names; rows are newest first and update live.
- Rows show customer or sale type, date, total, effective paid/partial/pending/overdue state, and voided history. Search covers customer name, notes, and sale ID. Tapping a row opens transaction detail with the stored ID.
- Added explicit loading, empty, no-match, error/retry states. Preserved both existing create choices and routes; the Credit Sale screen/service were not changed.
- New in-memory widget tests pass **4/4**. Sale form and transaction regressions pass **23/23**; sale/purchase detail variant tests pass **2/2**. Targeted analysis reports **No issues found**.
- Formatting reports zero changed files; standalone Dart exits 1 after a denied telemetry timestamp update. `git diff --check` exits 0. Web build passes in **297.3s** and localhost returns HTTP 200 for the app shell, `main.dart.js`, and `sqlite3.wasm`.
- No database schema, dependency, financial write, or real business data changed.
- At this earlier checkpoint, A-14 was next; it is now completed in the current checkpoint above.

## Completed bounded loop: Product Details related names (A-06/A-07, 2026-10-27)

- Added single-record category and supplier providers backed by the existing repositories.
- Product Details now shows the saved category/supplier names instead of database identifiers. Failed lookups show `Unavailable`; a missing supplier record shows `Unknown supplier`; null relations produce no row.
- Product management widget suite passes **17/17**; stock/variant regressions pass **9/9**. Changed-file analysis reports **No issues found**.
- Formatting reports 0 changed files; standalone Dart exits 1 after a sandbox-denied telemetry timestamp update. `git diff --check` exits 0. `flutter build web --no-pub` passes in **248.3s**; the local shell, compiled JS, and SQLite WASM return HTTP 200.
- No schema, service, dependency, or business-data changes were made.
- Next proposed slice: offline receipt PDF/print/share from saved receipt and business data. User approval is pending; do not implement until answered. Automatic WhatsApp delivery remains out of scope.

## Combined verification checkpoint (2026-10-27)

- Full `flutter test --no-pub --reporter expanded` passes **284/284** after the sales-history and Product Details relation-name loops. No business database or backup was used.
- At this earlier checkpoint, the A-14 contents/layout plan was awaiting approval; it was later approved and implemented as recorded in the current checkpoint above.

## A-08 money precision boundary verified (2026-10-27)

- Source uses SQLite `REAL`, Dart `double`, `roundMoney` at two decimal places, and two-decimal display. Setup stores a free-text currency label without ISO minor-unit scale metadata.
- Documented the effective two-decimal behavior and exact-representation migration needs in `docs/agent/DECISIONS.md`. No currency policy was inferred and no money/schema behavior changed.

## Completed bounded loop: expense-purpose service validation (A-08, 2026-10-27)

- `ExpenseService.recordExpense` now trims the expense purpose and rejects blank/whitespace descriptions before opening its transaction.
- TDD regression tests first failed because blank purposes were persisted and padded text was not normalized. After the service change, the financial validation suite passes **21/21**; expense form passes **1/1**; expense history passes **2/2**.
- Targeted `dart analyze` reports **No issues found**. `dart format --output=none --set-exit-if-changed` reports **0 changed files**. Full `flutter test --no-pub --reporter expanded` passes **286/286**.
- Tests use an in-memory database; rejected calls leave expense, cash, and audit tables empty. No schema, dependency, or money representation changed.
- At this earlier checkpoint, A-14 was next; the implementation and verification are recorded in the current checkpoint above.

## Completed bounded loop: supplier-payment void UI (A-08/A-16, 2026-10-27)

- Transaction detail now offers `Void supplier payment` for unvoided supplier payments. The dialog explains that the supplier balance and any cash entry are reversed, while payment and receipt history remain. Confirmation calls the existing transactional `SupplierPaymentService.voidPayment`; cancellation performs no write.
- On success, the screen refreshes transaction details/history, all receipt data, dashboard/reports, supplier overview, and payment options. Existing customer-payment void behavior remains confirmation-gated.
- TDD widget tests first failed because no supplier void action was present. Financial service regressions verify cash reversal is idempotent, supplier balance is restored, voided receipt/audit history remains, and noncash voids do not change physical cash.
- Financial transaction validation passes **23/23**, transaction void UI passes **4/4**, targeted analysis reports **No issues found**, formatting is clean, and full `flutter test --no-pub --reporter expanded` passes **290/290**. `flutter build web --no-pub` passes in **250.3s**; the localhost shell, `main.dart.js`, and `sqlite3.wasm` return HTTP 200.
- No schema, dependency, or business-data changes were made. Tests use in-memory databases.
- At this earlier checkpoint, A-14 was planned; the implementation and verification are recorded in the current checkpoint above.

## Completed bounded loop: native offline persistence across restart (A-12, 2026-10-27)

- Added `test/offline_persistence_test.dart` with a temporary file-backed SQLite database and real `ProductService`, `SaleService`, and `ReceiptService` operations.
- The test records opening inventory and a discounted cash sale, closes and reopens the database, verifies the sale receipt, exact default variant, stock, and cash entries, then records another sale after restart and checks persisted totals/history.
- Focused test passes **1/1**, targeted analysis reports **No issues found**, `git diff --check` is clean, and the full Flutter suite passes **291/291**. It verifies the current host's native file-backed database only; Android/iOS and browser-profile restart behavior remain open. The test has no network-service dependency and uses no business data.
- No production source, schema, dependency, or money representation changed in the persistence test. A-14 was still awaiting approval at that checkpoint; see the current checkpoint above.
