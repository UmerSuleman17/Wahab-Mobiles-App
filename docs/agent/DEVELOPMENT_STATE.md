# Development state

## iOS deployment preparation

Added CocoaPods configuration, raised the iOS deployment target to 13, and
added a Codemagic TestFlight workflow and setup guide in
`docs/IOS_TESTFLIGHT.md`. Receipt PDF sharing now supplies a popover origin
for iPad. Flutter remains pinned to 3.24.5. A signed iOS build and device
acceptance require Codemagic macOS and Apple signing credentials.
Windows dependency resolution succeeded with the existing lockfile. The full
Flutter suite passed 389/389 after the iOS adapter changes. Analysis reports
20 existing info-level findings and no warnings or errors. The iOS backup
picker accepts custom backup extensions through the document picker and
validates the filename before restore. No signed IPA has been built.

## Daily cash audit checkpoint

Signed daily cash categories now reconcile with ledger movements. Daily Cash shows opening plus incoming and outgoing totals. The dashboard shows opening cash, cash received and paid, and saved physical counts and differences. The full Flutter suite passed 389/389 and the web build passed in 271.9s. Targeted cash analysis passed. See DAILY_CASH_AUDIT.md for remaining work.

Updated 2026-12-10. The 2026-10-15/16 bootstrap and UI notes below are historical checkpoints; later mission checkpoints record subsequent work. No business data was changed during these tasks.

### Latest bounded loop: schema v9 numeric database guards (2026-12-10)

Schema v9 installs SQLite triggers that reject nonnumeric/non-finite values and enforce established sign rules on product/variant prices and stock thresholds, sale/purchase totals and items, payments, expenses, receipts, reminders, and cash/stock ledger values. Cash entries and stock movements remain signed; negative stock remains supported by the existing setting, and signed stock transaction totals remain valid. The migration adds triggers only: it does not rewrite old rows or change the REAL/double representation.

The numeric guard suite passes **7/7**; report service regression tests pass **4/4**; and the full suite passes **388/388**. Targeted analysis reports **No issues found**. Whole-project `flutter analyze --no-pub` exits 1 for **20 info-level lints** and reports no warnings/errors. Formatting reports **0 changed files**, and `git diff --check` exits 0. `flutter build web --no-pub` passes in **211.1s**. The local preview at `http://127.0.0.1:8899/` serves `/`, `/index.html`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200; WASM uses `application/wasm`. Tests use in-memory or temporary databases; no business database was used. The migration does not audit or repair pre-existing invalid values, and remaining PRD workflows/native acceptance are open.

### Previous bounded loop: schema v8 receipt-reference integrity (2026-12-10)

Schema v8 ensures each receipt points to an existing transaction of the matching type and prevents deleting/changing the ID of a transaction while its receipt remains. Sale, purchase, customer-payment, supplier-payment, and credit-sale down-payment flows insert the transaction before its receipt within the same Drift transaction. The receipt-link tests pass **3/3**, receipt-list tests **5/5**, financial transaction tests **49/49**, bank-account payment tests **5/5**, native backup tests **15/15**, and the full suite then passed **381/381**.

### Previous bounded loop: database-enforced product code uniqueness (2026-11-15)

Schema v7 installs SQLite triggers on fresh databases and upgrades from earlier versions. They enforce trimmed, case-insensitive SKU/barcode uniqueness across products and variants on insert/update while allowing a product row to mirror its own default variant. This avoids rewriting legacy rows during migration; existing rows and financial history are preserved.

The three focused trigger tests pass **3/3**, the v1-to-current schema migration test passes **1/1**, native backup tests pass **15/15** including the previously supported v4 backup, and targeted analysis reports **No issues found**. The full suite passes **378/378**; Dart format reports **0 changed files** and `git diff --check` exits 0. `flutter build web --no-pub` passes in **194.8s**; the local shell matches `build/web/index.html`, and `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200 with WASM served as `application/wasm`. No business database was used.

### Previous bounded loop: Settings category maintenance and native restore audit (2026-11-15)

Settings now exposes category create/rename/delete through a service; mutations are validated, transactional, audited, and deletion is blocked while products reference the category. Native staged `.db` restore writes a value-free restore event to the reopened database after successful lifecycle completion, while audit failure triggers rollback. Restored bank-account re-entry metadata is updated transactionally.

The category service/widget tests pass **8/8**, native backup service tests pass **15/15**, and the full Flutter suite passed **375/375** before the schema v7 work. Targeted analysis reported **No issues found**. The preceding web build and final format/diff check passed. No real business data was used.

### Previous bounded loop: portable backup audit events (2026-11-06)

Portable `.wmbak` export now records a value-free backup event after the snapshot is captured, so the event does not appear inside the file being exported. Portable restore appends a value-free restore event inside the existing replacement transaction; an audit insert failure rolls back the restored rows. Native `.db` backup audit coverage and category CRUD remain open.

`test/portable_backup_service_test.dart` passes **16/16**, including export/restore events and rollback on audit failure. Targeted analysis reports **No issues found** and Dart format reports **0 changed files**. The full Flutter suite passes **366/366**. Whole-project `flutter analyze` exits 1 for **20 info-level lints**, with no warnings/errors. `flutter build web --no-pub` passes in **117.2s**; `http://127.0.0.1:8899/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200, with WASM served as `application/wasm`. Tests use in-memory databases; no business data was accessed or changed. Native build/device acceptance and the remaining PRD work stay open.

### Previous bounded loop: login/logout audit events (2026-11-06)

Successful PIN logins now write a value-free admin login event in the same transaction that clears failed-attempt state. Successful legacy credential migration keeps its existing update event and adds the login event. Settings logout writes a value-free logout event; if audit storage is unavailable, the app still clears the local session and warns the user.

`test/auth_service_test.dart` passes **13/13** and `test/settings_logout_test.dart` passes **2/2**. The stock invariant suite passes **17/17**; product variant/form suites pass **28/28**. Targeted analysis across seven changed Dart files reports **No issues found**, and formatting reports **0 changed files**. The subsequent full suite passes **366/366** after portable backup audit coverage. Native device/build acceptance and remaining PRD work stay open. Tests use in-memory databases except existing temporary-file migration tests; no business data was accessed.

### Latest bounded loop: product audit coverage (2026-11-06)

Product creation now records one create audit event whether or not opening stock is entered. Product metadata edits add an update event listing changed field names only, so free-form notes and field values are not copied into audit history. Stock adjustments retain their separate ledger/audit records. The events share the existing `ProductService` transaction; audit insertion failures roll back the product change.

`test/stock_invariant_test.dart` passes **17/17**; the product variant and product management suites pass **28/28**. Targeted analysis reports **No issues found** and Dart format reports **0 changed files**. The previous full-suite baseline was **356/356** before this product-audit change; the full suite and web rebuild have not been rerun afterward. All fixtures use in-memory SQLite; no business data was accessed or changed.

### Latest bounded loop: receivables, reminders, and PIN audit trail (2026-11-06)

Added dashboard totals for open receivables, due today, overdue, and affected customers, plus a per-credit-sale report with all/pending/due-today/overdue/paid and sale-date filters. The saved reminder template is editable in Settings and is used by customer-profile manual WhatsApp drafts; delivery remains user initiated with no scheduler or automatic send. The shared formatter now keeps currency labels single when templates use `[Currency]`. The dashboard receivables header wraps on compact widths. Admin PIN changes and successful legacy credential upgrades now write a value-free admin audit event in the same transaction as the hash update.

All four Flutter test shards pass: **96/96, 97/97, 87/87, and 76/76** (**356 total**). The focused authentication service suite passes **11/11**. Targeted analysis of the auth repository, dashboard screen, and auth tests reports **No issues found**; format reports **0 changed files**. `flutter build web --no-pub` passes in **276.1s**; `http://127.0.0.1:8899/` serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200. Native device/build acceptance remains pending. Test fixtures use in-memory databases; no business data was read or changed.

### Previous bounded loop: credit-sale entry (2026-11-04)

Replaced the hardcoded credit-sale preview with a working form using saved customers and the existing variant-aware sale line editor. The form validates discount, received amount, outstanding amount, due date, and bank-transfer account attribution, then calls the existing atomic `SaleService.createCreditSale`; success refreshes stock, customer, sales, transaction, and receipt providers. WhatsApp messaging is described truthfully as a user-opened draft, not automatic delivery. No schema or dependency changes were needed.

The new credit-sale widget tests, existing cash-sale form tests, and financial validation suite pass **61/61** (financial suite **49/49**). Targeted analysis reports **No issues found**. `flutter build web --no-pub` passes in **218.3s**. The local preview at `http://127.0.0.1:8899/` returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`. Native device verification and the full Flutter suite remain unverified. Fixtures use in-memory databases.

### Previous bounded loop: encrypted portable backups (2026-11-04)

New `.wmbak` exports use format v2 with Argon2id-derived AES-GCM encryption and a user passphrase (minimum 12 characters, never stored). The encrypted payload is the existing validated logical snapshot; restore remains transactional. Legacy format-v1 plaintext files remain importable and the confirmation warns users before replacing data. Native `.db` restore was not changed. The UI prompts for export confirmation and import unlock, and reports generic wrong-passphrase/damaged-file errors.

The portable backup service and screen suites pass **17/17**. Focused `flutter analyze` on the service, screen, and tests reports **No issues found**; format reports **0 changed files**. `flutter build web --no-pub` passes in **242.1s**. The full Flutter suite and native device builds were not run. Test fixtures use an in-memory database; no business data was read or changed.

### Next bounded task

Continue the remaining unblocked PRD implementation slices and update acceptance evidence. Native build/device acceptance remains pending. Keep the §23/§50 scope conflict visible and WhatsApp delivery manual-only; resolve the authentication-session persistence behavior before changing it. The app and Mission 04 are not complete.

### Latest bounded loop: financial report/void reconciliation (A-08/A-16, 2026-10-29)

Added three in-memory cross-service regressions: a voided cash expense disappears from the active-expense report while its `-25/+25` cash entries net to zero; voiding a purchase and supplier payment reconciles supplier due `5 → 7 → 0`, removes the purchase from the active purchase report, and retains four reversal/history cash rows that net to zero; and voiding a cash sale removes it from active sales, retains `-10/+10` cash history, restores stock, and preserves receipt/audit/stock history. The A-16 source/test review found no app-level delete method for financial-history tables; customer, product, and category deletion regressions plus existing supplier, variant, and bank-account tests verify history guards. Portable restore intentionally replaces all Drift table rows in one transaction; native restore stages the candidate and preserves rollback.

`test/financial_transaction_validation_test.dart` passes **48/48**; targeted `flutter analyze` reports **No issues found**; Dart format reports **0 changed files**; `git diff --check` exits 0; and the changed test/docs files have no trailing whitespace. The refreshed full Flutter suite was stopped at the user's request: shard 0 completed **92/92**, and shard 1 was interrupted after 7 tests; shards 1–3 are not verified. The previous complete full-suite baseline was **331/331** before the three report-integration tests. Sharding avoids the earlier unsharded out-of-memory behavior. No production source, schema, dependency, money representation, or business data changed. Fixtures use in-memory databases; no web rebuild was needed. Codebase Memory and direct source/test review were used. Flutter's SDK is under Downloads; sandboxed wrapper access to its cache lockfile was unavailable, so verification ran with SDK cache access. No restore was run against business data.

### Next bounded task

Resume the full suite at shard 1 and run shards 1–3 sequentially with the same four-shard settings; shard 0 is already verified at 92/92. Record exact completed shard counts. Then select the next A-08 gap from `COMPLETION_AUDIT.md`, preferably one in-memory customer collection/down-payment/report reconciliation, without expanding the unresolved credit/receivables scope. Keep bank references attribution-only and restore as an explicit whole-database replacement path.

### Latest completed bounded loop: offline receipt PDF/print/share (A-14, 2026-10-27)

Implemented the approved A4 saved-data output. Sales/purchases are itemized with saved variant identities, saved line/summary amounts, repeated table headings, and pagination. Customer/supplier payments are vouchers with the saved amount and party/payment details. Saved business/receipt settings, logo when readable, receipt identity, notes, and void state are honored. The receipt preview exposes Print / Save PDF and Share PDF only after loading; cancellation and platform errors do not claim failure/success delivery or mutate receipt state.

The complete Flutter suite passes **309/309**; the three receipt output suites pass **20/20**; targeted analysis reports **No issues found**; formatting reports **0 changed files**. `flutter build web --no-pub` passes in **293.6s**; the local preview at `http://127.0.0.1:9012/` serves `/`, `/main.dart.js`, and `/sqlite3.wasm` with HTTP 200. Native printer/share dialogs were not exercised. Visual raster review was unavailable because `pdftoppm` is missing from the runtime. Built-in Helvetica does not cover Urdu or characters above U+00FF; a licensed offline Unicode/RTL font is a remaining limitation. No schema or dependency changes were made and tests use in-memory data.

### Completed bounded loop: live Inventory tab (A-03/A-06, 2026-10-27)

Replaced the Inventory tab's hardcoded counts and example rows with saved products from `productListProvider`. Metrics now derive from saved quantities and thresholds; search covers name, brand, model, SKU, and barcode; category and stock-status filters apply to persisted rows. Product cards show saved identifiers, category, quantity, price, and stock status and navigate with the real product ID. Loading, retryable error, no-product, and no-match states are explicit; clearing filters also clears the visible search field. Empty states use natural height so their actions remain reachable on compact screens and with enlarged text.

The new `test/inventory_screen_test.dart` covers saved metrics, real-ID navigation, quantity-based status filters, category/search filters, and clearing filters. The focused inventory suite passes **3/3**; the responsive design suite passes **16/16**; targeted analysis reports **No issues found**; formatting is clean; and the full Flutter suite passes **294/294**. Tests use provider fixtures and do not open a business database. No schema, dependency, financial calculation, or money-representation change was made. `flutter build web --no-pub` passes in **319.9s**; the static preview at `http://127.0.0.1:9012/` returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`. Native-device verification remains unperformed.

### Completed bounded loop: native offline persistence across restart (A-12, 2026-10-27)

Added `test/offline_persistence_test.dart` using a temporary file-backed SQLite database and real `ProductService`, `SaleService`, and `ReceiptService` calls. The test persists opening stock and a discounted cash sale, closes/reopens the database, verifies sale/receipt/exact-variant/stock/cash state, and confirms a second sale can be recorded after restart. Focused test passes **1/1**, targeted analysis reports **No issues found**, `git diff --check` is clean, and the full Flutter suite passes **291/291**. This verifies native file-backed persistence on the current host only; Android/iOS lifecycle and browser-profile restart behavior remain unverified. No production source, schema, dependency, or business data changed.

### Completed bounded loop: supplier-payment void UI (A-08/A-16, 2026-10-27)

Transaction details now show a confirmation-gated void action for unvoided supplier payments and call the existing `SupplierPaymentService.voidPayment`. After success, transaction/receipt, dashboard/report, supplier overview, and payment-option providers refresh. Tests verify cancel/confirm, supplier balance restoration, cash reversal idempotence, retained receipt/audit history, and no cash movement for noncash methods. Financial validation passes **23/23**, transaction void UI **4/4**, targeted analysis reports **No issues found**, formatting is clean, and full Flutter tests pass **290/290**. The web build passes in **250.3s**; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200 at `http://127.0.0.1:9010/`. All fixtures use in-memory databases.

### Completed bounded loop: expense-purpose service validation (A-08, 2026-10-27)

`ExpenseService.recordExpense` now trims the purpose and rejects blank/whitespace values before starting a Drift transaction. The in-memory tests verify invalid calls create no expense, cash, or audit rows and valid purposes match across the expense and cash records. Financial validation passes **21/21**, expense form **1/1**, expense history **2/2**, changed-file analysis reports **No issues found**, formatting reports zero changes, and the full Flutter suite passes **286/286**. No schema, dependency, or money representation changed; no business database was used.

### Completed bounded loop: supplier management (A-03, 2026-10-27)

Supplier list/add/edit/detail now use persisted data. The list searches name, phone, and email and displays balances computed from active purchases and payments. Details show contact/notes, outstanding balance, total purchases, and purchase history including voided records; purchase/payment totals refresh when their forms save. The edit route is corrected. `SupplierService` validates names and commits CRUD with audit entries atomically. Deletion remains blocked when purchase/payment history exists and only unlinks products for a history-free supplier.

Focused verification: combined supplier service/screen and purchase/supplier-payment regression suites pass **30/30**. Changed-file `dart analyze` reports **No issues found**, and `git diff --check` exits 0. `flutter build web --no-pub` passes in **241.1s**; `http://127.0.0.1:9010/`, `/main.dart.js`, and `/sqlite3.wasm` all return HTTP 200. No schema, dependency, or financial calculation changes were made. Full app release acceptance remains incomplete.

### Completed bounded loop: Bank Transfer account references (2026-10-27)

Schema v6 adds nullable, restricted foreign-key references from sales, purchases, customer payments, supplier payments, and expenses to masked saved-account metadata. Bank Transfer flows in the existing sale, purchase, customer-payment, supplier-payment, and expense screens use a searchable masked picker. Account selection is required for a positive bank payment, validated again inside the existing Drift transaction, and retained on the financial row, including linked credit-sale down payments. Referenced accounts cannot be removed; voids retain the attribution. The user decided these references are attribution only: do not post bank balances or change the physical-cash ledger.

Portable schema-v4/v5 backups remain supported; native v4/v5 candidates migrate in staging. Restored accounts require identifier re-entry. Focused migration/backup/payment/form tests pass **75/75** and the full Flutter suite passes **251/251**. Targeted analysis of changed files reports **No issues found**; `git diff --check` is clean. Whole-project Flutter analysis reports only the repository's existing info-level diagnostics (26; Flutter exits 1 because infos are enabled). `flutter build web --no-pub` passes in **254.9s**; the updated local preview at `http://127.0.0.1:9010/` returns HTTP 200 for the app shell, `main.dart.js`, and `sqlite3.wasm`.

The existing Credit Sale screen remains a placeholder under the earlier bounded-scope decision. The service accepts and stores a bank account for a credit-sale down payment, but that screen is not wired to the business service yet. The PRD's conflicting receivables scope remains unresolved.

### A-13 restore validation source check (2026-10-27)

The older instruction describing size/schema-only restore checks is stale. Current `BackupService` stages supported v4/v5 upgrades, checks SQLite integrity and foreign keys, requires the current version and full expected schema, then closes, saves rollback state, replaces, reopens, revalidates, and rolls back on failure. `test/backup_service_test.dart` covers malformed/incompatible candidates, valid restore/reopen, staged migration, and injected reopen failure. This was a source/test review only; no business database was opened or modified. Android/device and concurrent-restore behavior remain unverified. No duplicate restore change is needed.

### Completed bounded loop: saved bank-account vault and restore safety (2026-10-27)

Schema v5 adds a `bank_accounts` metadata table with no full account-number column. `BankAccountService` validates and masks identifiers, while the full value is stored through the existing `flutter_secure_storage` dependency behind an injectable vault. Settings now supports add/edit/re-enter and confirmation-gated removal; list rows remain masked. SQLite failures leave the account marked as requiring re-entry.

Portable `.wmbak` export includes masked metadata only; restore marks every imported account as requiring re-entry and accepts schema-v4 backups by normalizing the missing account table. Native `.db` validation migrates a v4 candidate in a temporary copy before replacement; the live restore callback marks accounts for re-entry after reopen. Neither backup contains the secure-store value.

The focused bank account, schema migration, portable backup, and native backup suites pass **31/31**. Targeted analysis of changed bank-account, route, migration, and backup files reports **no issues**. A full-suite run reached 221 passing tests before it was interrupted; it reported two stale schema-version assertions and a provider-test timeout. The two v1/v3 migration suites and the provider test pass when run in isolation after updating the expected current version to 5. The full suite still needs a fresh run. No web build or secure-storage browser smoke test was run in this loop.

This earlier loop is complete. The web rebuild and localhost smoke test have passed. The later A-13 source check confirms staged restore integrity/version validation and rollback are already implemented and tested; do not repeat that work. Bank balance posting is explicitly out of scope by user decision; no cash-ledger movement is added for Bank Transfer.

## Mission 04 repair checkpoint — 2026-10-27

The A-07 scanner lookup/navigation and sales-origin Add-to-Sale flows, product form/catalog persistence, mobile fields, Product Details variant management, variant-aware stock/sale/purchase entry, saved receipt preview, payment-method capture across sale, purchase, customer collection, supplier payment, and expense, and local saved bank-account management are implemented. Manual barcode/SKU entry and fake camera detections use Riverpod lookup; variant barcode/SKU scans return the exact variant and preselect it in Stock In/Out and the existing sale form. Schema v6 carries variant/history links, a history-preserving customer-payment void flag, masked bank-account metadata, and transaction account references. Daily Cash and Cash Close read the physical cash ledger and persist atomic, audited drawer counts. Reports now use date-keyed providers for service-backed metrics and rows; the dashboard shows provider-backed sales, expected cash, supplier balances, stock counts, expenses, and recent activity. Sale and purchase transaction details now show persisted line items with exact variant labels, quantities, unit prices, and line totals. The transaction list exposes text, amount, and product filters through the existing repository filter path. The return audit confirms sale/purchase voids use exact line variant IDs and atomic return movements; Mission 04 does not define a separate partial-return/refund workflow. Bank Transfer records the chosen account without changing balances or physical cash. The existing Credit Sale UI remains a placeholder; broader credit/receivables scope resolution remains incomplete.

- Scanner widget/provider tests: 18/18; scanner plus cash-sale form regression suites: 28/28; stock-form tests: 9/9; stock-invariant service tests: 14/14; purchase tests: 14/14. Existing sale/void and purchase/void non-default-variant regressions pass.
- Customer collections and credit-sale down payments now have linked receipts. `CustomerPaymentService.voidPayment` atomically retains/marks the payment, restores sale balance/status using normalized legacy amounts, reverses only linked cash, and audits the void. Voiding a sale marks linked collection records void; receipt and transaction history reflect that state. Portable backups preserve void state.
- Full Flutter suite after the customer-payment void UI loop: **217/217 passed**. Dashboard provider/UI tests pass **18/18**, covering saved totals, physical-cash separation, refresh after transaction invalidation, activity display, layout, and navigation. Report service/widget tests pass **3/3** using in-memory data to check date/void filters, payment labels, cash reconciliation, snapshot balances, variant labels, and variant-aware stock value. Transaction void UI tests pass **2/2** for confirmation/cancel behavior; existing service coverage verifies retained history, sale-balance restoration, cash reversal, and audit. Database fixtures are in-memory or temporary only.
- Payment-method slice: a shared selector captures Cash, Bank Transfer, Other, and Credit Card for Sale and Purchase. The credit-card enum value is appended at index 3, preserving existing stored indexes. Noncash services continue to leave the physical-cash ledger untouched; unpaid/credit transaction rows do not claim an actual payment method. The focused payment, form, service, history, and receipt suites pass **60/60**.
- `flutter analyze --no-pub`: **0 warnings/errors and 37 info-level lints**; Flutter exits 1 because info diagnostics are present. None are in the payment-method changes. The analyzer needed SDK cache access outside the writable workspace.
- Targeted analysis reported **no issues found**; Dart exits 1 after printing the known external AppData telemetry timestamp access-denied diagnostic. Formatting was applied to touched Dart files; its process prints the same telemetry diagnostic.
- `flutter build web --no-pub` passed in 191.8 seconds after the receipt screen changes. The built app is served at `http://127.0.0.1:8080/` and returned HTTP 200 for the shell, compiled program, and SQLite WASM asset. The browser reached the business setup screen with no console warnings/errors. Physical Android/iOS camera behavior and native device builds remain unverified.
- Customer collection, supplier payment, and expense forms now capture methods and call services. Cash Close validates finite nonnegative counts and saves its closing plus audit record atomically; re-closing updates the date's existing row and logs the previous values. Targeted Flutter analysis of the seven cash files reports **No issues found**.
- Targeted analyzer on report and dashboard source/test files reports **No issues found**. Whole-project `flutter analyze --no-pub` found **25 info-level lints**, no warning/error diagnostics, and exited 1 because info diagnostics are enabled.
- `flutter build web --no-pub` passed in 250.1 seconds after the final transaction-detail/report refresh change. Loopback-only server PID 25748 serves `http://127.0.0.1:8080/`; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200, with WASM served as `application/wasm`.
- Customer-payment detail now offers a confirmation-gated void action for active customer-payment records. It calls the existing transactional service and invalidates detail, transaction history, dashboard, and report state; a canceled dialog does not call the service. Targeted analysis of the changed screen/test reports no issues. Whole-project analysis still finds 25 info-level lints and no warnings/errors (exit 1 due to info-level findings).
- Scanner-origin Add-to-Sale now opens scanning from the existing sale form, returns an exact product/variant selection, and preserves the sale form/cart. Unknown and globally opened scans do not offer Add-to-Sale. The combined scanner/sale tests pass 28/28; the full suite passes **219/219**; targeted analysis of six changed Dart files reports **No issues found**. `flutter build web --no-pub` passed in **249.6 seconds**; the loopback preview at `http://127.0.0.1:8080/` and its `/main.dart.js` and `/sqlite3.wasm` assets return HTTP 200. Camera behavior is verified with a fake platform, not physical hardware. The user decided portable backups may include masked bank-account metadata only; full numbers must be re-entered after restore. Device-local protection and noncash settlement remain open. The §23/§§51–58 scope conflict and detailed receivable/status filters remain open.
- Expenses now load saved rows through `ExpenseRepository`; the screen shows purpose, category, payment method, date, optional reference, and void status. The current-month total excludes voided and future-dated rows. Focused history/provider/form tests pass **4/4**; targeted analysis of five changed Dart files reports **No issues found**. No schema or dependency changes were made.
- Sale/purchase transaction details now fetch saved line items from existing repositories and show product, exact variant label, quantity, unit price, and line total. Repository tests verify both detail queries preserve the linked variant. The focused transaction-detail/history/void group passes **14/14**; targeted analysis of 12 changed Dart files reports **No issues found**.
- Transaction filter UI now exposes minimum and maximum amounts. It accepts finite nonnegative values, rejects a maximum below the minimum, and preserves the existing search/type/status/date filters. The repository already applied inclusive amount and case-insensitive text matching; added regression coverage confirms the behavior.
- Focused transaction-screen tests pass **10/10**; repository tests pass **4/4**; targeted analysis of the changed screen and both test files reports **No issues found**. The latest full-suite result remains **219/219**, from before these focused changes. A fresh Flutter debug web run serves the current source at `http://127.0.0.1:9002/`; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200, with WASM served as `application/wasm`. No full suite, release web build, or native build was run in this slice.
- Transaction filters also expose a provider-backed product picker, preserve a previously selected ID if it is no longer in the catalog, support retry after catalog-load failure, and apply alongside amount bounds. The full Flutter suite now passes **230/230**; targeted analysis of the transaction screen and tests reports **No issues found**. The debug web preview at `http://127.0.0.1:9002/` remains live and serves the required assets with HTTP 200.
- The saved-account vault and backup safety loop is complete. Next, add account selection and transaction references to Bank Transfer forms; preserve the separate physical-cash ledger. Ask for an explicit settlement choice before adding bank/card balances. The §23/§§51–58 customer-credit scope conflict remains open.
- The return requirements audit is complete: preserve exact variant IDs and transaction history on void; do not infer a separate partial-return or noncash refund policy.

### Variant foundation implementation (verified 2026-10-27)

- Added Drift schema v3 with `ProductVariants`, default-variant indexes, and nullable `variant_id` foreign keys for sale items, purchase items, and stock transactions. Migration backfills existing rows after creating one default variant for each product.
- Product repository writes initialize/update default variant metadata; ledger stock changes update the selected variant and recalculate the parent product aggregate. Sale/purchase writes and void reversals now retain variant IDs.
- Added regression tests for the migration, aggregate/ownership rules, reversal links, and portable backup preservation.
- Full Flutter suite passes **122/122**, including the migration, aggregate/ownership, sale/purchase reversal, and backup-link tests. Drift generation succeeded with 249 outputs. Targeted Dart analysis reported no issues, followed by the known AppData telemetry access-denied message.
- `flutter build web --no-pub` passed in 227.4 seconds; `http://127.0.0.1:8765/` returned HTTP 200.

### Product variant management (verified 2026-10-27)

- Product Details lists default and additional variants with specifications, identifiers, prices, and stock. It supports adding/editing metadata and prices, plus removing unused non-default variants only.
- Opening stock uses the atomic inventory ledger. Metadata edits do not change quantity. Default variants and variants with nonzero stock or any stock/sale/purchase history are protected from deletion.
- SKU/barcode checks cover both product and variant rows. General Product variants use SKU/barcode identity; Mobile Phone variants can use RAM/storage/color. Default variant edits continue mirroring the existing product fields.
- Focused variant service tests pass 9/9; Product Details widget suite passes 15/15; full Flutter suite passes 134/134. Targeted analysis reported no issues, followed by the known AppData telemetry access-denied message. Final web build passed in 224.4 seconds and `http://127.0.0.1:8765/` returned HTTP 200.
- Remaining variant work at this checkpoint was sale/purchase line selection, non-default barcode scanning, and variant labels in returns, receipts, and reports. Cash-sale and purchase line selection and non-default scanner matching have since been completed; receipt preview now shows saved sale/purchase variant labels, while returns and report labels remain.

The bootstrap note below that no Git repository existed records the historical bootstrap state. Current tool state reports an existing Git worktree; this mission did not initialize it, stage files, or revert prior user changes.

## Workspace state

- Workspace: C:\Users\DEEL\Desktop\WM_APP
- At bootstrap no `.git` directory was present. The current workspace has an existing Git worktree; this mission did not initialize Git, stage changes, or revert existing work.
- No dependency versions were upgraded. `sqlite3` 2.4.5 was promoted from transitive to direct because restore validation now uses its read-only SQLite API; `flutter pub get` completed successfully.
- Agent guidance and audit notes were added in AGENTS.md and docs/agent/.

## Baseline commands

| Command | Result |
| --- | --- |
| flutter doctor -v | Command completed. Flutter 3.24.5 stable / Dart 3.5.4. Android SDK/Android Studio and Visual Studio C++ workload are missing; Chrome and Windows/Chrome/Edge devices are available. |
| flutter pub get | Passed; dependencies resolved without upgrades. Pub reported 99 newer incompatible versions. |
| dart analyze lib | Exit 0; 32 info-level lints, no warnings or errors. |
| flutter analyze | Exit 1 because of the same 32 info-level lints; no warnings or errors. |
| flutter test | Exit 1. The existing WmApp smoke test fails because the splash screen's two-second Future.delayed leaves a pending fake timer at test teardown (lib/features/splash/presentation/splash_screen.dart:23). |

The analyzer findings were not changed in this audit. Platform builds were not attempted because the Android SDK and Windows C++ toolchain are unavailable.

## Mission 07 completion audit checkpoint (2026-10-25)

The full 58-section PRD traceability checklist and bounded repair plan are in `docs/agent/COMPLETION_AUDIT.md`. Baseline statuses: 1 PASS, 43 PARTIAL, 13 FAIL, 1 BLOCKED. The blocked requirement is the PRD conflict between §23 and §§51–58. Source review reconfirmed that setup does not persist, the PIN is reversible fixed-prefix Base64, protected routes have no central guard, and most of the 37 screens are not service/provider wired.

- `flutter test --no-pub --reporter expanded`: 40 passed, 3 failed. The 2 in-memory backend tests cannot load `sqlite3.dll` in this Windows test process (error 126); the smoke test fails on the pending two-second Splash timer.
- `dart analyze --format machine lib test`: exit 0, 37 info-level diagnostics and no warnings/errors. Full output is saved at `docs/agent/dart_analyze_baseline.txt`.
- `dart format --output=none --set-exit-if-changed lib test`: check reports 60 files would change; it made no edits. Format only files changed during repairs.
- Codebase Memory was queried for AuthService, SaleService, PurchaseService, and CustomerPaymentService as static navigation hints. The graph remains stale and noisy; all conclusions must be verified against source.
- No application source or live business database has been changed during this audit checkpoint. No Git repository was initialized.

Immediate execution order is test harness/splash stability, PIN migration/access control, atomic setup, financial and inventory invariants, then end-to-end screens grouped by workflow. Android/iOS build acceptance remains blocked by missing platform tooling.

### A-17 baseline repair completed

Updated 2026-10-25. The Windows backend test now explicitly loads the OS `winsqlite3.dll` for in-memory tests, matching the test-only approach already used by restore tests. Splash now uses a cancellable two-second Timer and cancels it in `dispose`, preserving the minimum display behavior while allowing clean teardown.

- Focused backend integrity + widget tests: 3/3 passed.
- Full `flutter test --no-pub --reporter expanded`: 43/43 passed.
- `dart analyze --format machine lib test`: exit 0; 37 info-level lints, zero warnings/errors. See `docs/agent/dart_analyze_after_a17.txt`.
- Only the touched splash/widget/backend test files were formatted. The earlier whole-repo format check still reports 60 pre-existing files that differ from `dart format`; they were not reformatted en masse.

### A-01 authentication and A-02 setup implementation completed (2026-10-25)

- Admin PINs now use versioned Argon2id hashes with independent secure salts. Valid legacy Base64 records migrate only after successful login using compare-and-set; failed attempts do not mutate the credential. PIN replacement enforces 4–6 ASCII digits.
- Failed PIN attempts are throttled in local settings with an increasing cooldown. GoRouter protects every route outside splash/login/setup, logout clears the in-memory session, and completed setup redirects back to login.
- First-run setup now validates inputs and atomically saves the business, admin credential, default receipt settings, positive opening-cash ledger movement, and audit records. The wizard has no skip-to-dashboard action; successful setup proceeds to login. Tests cover rollback and persistence across a temporary database reopen.
- Focused setup/auth/route tests: 22/22 passed. Full `flutter test --no-pub --reporter expanded`: **65/65 passed**.
- `dart analyze --format machine lib test`: exit 0, 38 info-level diagnostics, zero warnings/errors; output is saved at `docs/agent/dart_analyze_after_setup.txt`.
- `flutter build web --no-pub`: passed, compiling `build/web` in 115.0 seconds. No Android/iOS builds were attempted because the SDKs/toolchains remain unavailable.
- `cryptography` 2.9.0 was added for Argon2id; no existing dependency versions were upgraded. No schema change or live business database/backup use occurred.
- At this checkpoint, the PRD status count was 1 PASS, 48 PARTIAL, 8 FAIL, 1 BLOCKED. Setup still lacks optional logo, bank/opening inventory, and custom receipt fields; most operational screens and financial invariants remain unfinished.

### A-08 first financial validation slice (2026-10-25)

- Sale and purchase services reject empty/invalid line values, non-finite totals, invalid discounts, and payment/status combinations before writing. Credit sales validate customer existence and cap down payments.
- Customer collections require an existing matching customer and open credit sale, reject unallocated/wrong-owner/void/overpaid payments, and normalize sale/payment/cash amounts consistently. Supplier payments are capped at the supplier's outstanding balance. Expenses and both payment services reject non-finite, zero, negative, and sub-cent amounts.
- Voiding a credit sale reverses cash entries linked through its collection payment IDs while retaining the sale and payment history. Purchase and other reversal semantics still need separate review.
- Focused A-08 and backend integrity tests: 12/12 passed. Full `flutter test --no-pub --reporter expanded`: **75/75 passed**.
- `dart analyze --format machine lib test`: exit 0, 38 info-level diagnostics, zero warnings/errors; output saved at `docs/agent/dart_analyze_after_a08.txt`. Changed financial Dart files pass `dart format --output=none --set-exit-if-changed`.
- Purchase void now checks the supplier balance inside the transaction and rejects a void that would leave more supplier payments than remaining purchases. Four unused repository methods that only marked sales, purchases, supplier payments, or expenses void were removed.
- `flutter build web --no-pub`: passed after these changes; build time 98.9 seconds. No live database or backup was used.
- Current PRD status count: 1 PASS, 50 PARTIAL, 6 FAIL, 1 BLOCKED. Continue A-06 product/stock invariants; bank accounting, receipt/void policy, and remaining financial reconciliation stay open under A-08/A-14.

### A-06 product and stock invariants (2026-10-25)

- Added `ProductService` and a kept-alive Riverpod provider. Product creation validates product fields through the repository; optional SKU/barcode values are trimmed and compared case-insensitively inside the write transaction.
- Product purchase/selling prices and quantities must be finite and nonnegative. Opening stock and subsequent quantity edits go through `Ledger.moveStock` with matching audit entries in the same transaction. Direct repository quantity writes and direct stock-history inserts were removed; `InventoryService.moveStock` now validates movement direction/value and wraps ledger changes in a transaction.
- Focused `test/stock_invariant_test.dart`: **11/11 passed**, including invalid inputs, stock/history/audit consistency, insufficient-stock rollback, duplicate and concurrent SKU rejection, direct mutation rejection, and injected ledger-failure rollback.
- Full `flutter test --no-pub --reporter expanded`: **86/86 passed**. `dart analyze --format machine lib test`: exit 0 with 38 info-level diagnostics and no warnings/errors. Changed Dart files were formatted.
- Final `flutter build web --no-pub`: passed, compiling `build/web` in 105.9 seconds.
- No database schema migration was added. Repository checks protect application writes, but existing databases are not audited for legacy duplicate SKU/barcode values and SQLite has no unique index for those fields. This 2026-10-25 checkpoint predates the provider-backed Inventory tab recorded above. Native Android/iOS builds remain unavailable without platform toolchains.
- PRD matrix remains 1 PASS, 50 PARTIAL, 6 FAIL, 1 BLOCKED because UI workflow integration and other actionable requirements remain. Next bounded task: A-09 transaction history filtering and cash/stock coverage.

### A-09 transaction-history backend slice (2026-10-25)

- `TransactionRepository` now includes standalone cash activity and unlinked stock movements, while avoiding duplicate rows for stock/cash entries already represented by sales, purchases, payments, or expenses.
- Sale and purchase rows carry their line-item product IDs. Product filters now match sale/purchase lines and stock movements; `TransactionFilter` also supports payment status. Existing type/date/customer/supplier/payment/amount/text filters remain available.
- RED-GREEN evidence: new tests first failed because product filtering returned unrelated sales and standalone cash/stock entries were missing. `test/transaction_repository_test.dart` now passes 3/3, including product matching for sales/purchases/stock, standalone ledger rows/date boundary, and payment status.
- Full `flutter test --no-pub --reporter expanded`: **89/89 passed**. The full post-A-09 `dart analyze --format machine lib test` exited 0 with 38 info-only diagnostics and no warnings/errors.
- Final `flutter build web --no-pub` after A-09: passed, compiling `build/web` in 107.2 seconds.
- PRD matrix is now 1 PASS, 51 PARTIAL, 5 FAIL, 1 BLOCKED. §18 is PARTIAL because the transaction list/detail UI still shows hardcoded sample rows and is not connected to the repository. Next task: wire those screens to the verified history data and provide filter/loading/empty/error states.

### A-03/A-09 transaction screens and A-15 reminder status correction (2026-10-26)

- Transaction list and detail screens now read `TransactionRepository` state. The list supports text search plus type/status/date filters, loading/empty/error/retry states, and navigation to the selected persisted transaction. Detail shows the saved record summary. Create/edit flows and full line-item/related-record detail remain out of scope.
- `test/transaction_screens_test.dart`: 6/6 pass. `test/reminder_service_test.dart`: 2/2 pass on in-memory SQLite. The reminder tests first reproduced the bug: `processPendingReminders` changed a due reminder from scheduled to sent without delivery. It was replaced by `getDueReminders`, which returns due scheduled reminders without changing their status or `sentAt`; future reminders are excluded. No scheduler or delivery integration was added.
- Full `flutter test --no-pub --reporter expanded`: **97/97 passed**. `dart analyze --format machine lib test`: exit 0 with 38 info-level diagnostics and no warnings/errors.
- Final `flutter build web --no-pub` after the reminder correction passed in 105.0 seconds. `flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8765 --no-pub` is active (terminal session 79517); an HTTP GET to `http://127.0.0.1:8765` returned 200 and served the Flutter shell document.
- PRD status remains 1 PASS, 51 PARTIAL, 5 FAIL, 1 BLOCKED. §18 remains PARTIAL because detail is summary-only and multiple screens/workflows remain incomplete. §§36/53 remain FAIL because no scheduler or actual WhatsApp delivery exists, though due reminders are no longer falsely marked sent.
- Next bounded task: reconcile payment-method storage/labels and implement distinct noncash accounting; document and test bank-account protection before saved-account support. Full ordering is in `docs/agent/NEXT_TASK.md`.

## Requested development tools

- **Superpowers:** installed at C:\Users\DEEL\.codex\superpowers, checkout bb92a77. The C:\Users\DEEL\.agents\skills\superpowers junction points to its skills directory; 15 skill directories were verified. Restart Codex to discover these skills in future sessions.
- **Ponytail:** Codex plugin ponytail@ponytail 5.2.0 is installed and enabled from the DietrichGebert/ponytail marketplace. Its manifest registers Node hooks for SessionStart, SubagentStart, and UserPromptSubmit. Review and trust them in Codex's /hooks UI, then restart Codex so the plugin is loaded.
- **Codebase Memory MCP:** version 0.11.0 installed at C:\Users\DEEL\AppData\Local\Programs\codebase-memory-mcp\codebase-memory-mcp.exe. Codex's global MCP entry is named codebase_memory and is restricted to this workspace through CBM_ALLOWED_ROOT. The official Windows installer was inspected and run with --skip-config, so it did not configure another client. The graph was indexed and queried during this audit. Re-index manually after changes because this workspace has no Git repository.

Existing Codex configuration was preserved; the requested marketplace/plugin and MCP entries were added without replacing the file.

## Current top risks

1. Financial inputs, payment ownership, and accounting reversals remain insufficiently validated.
2. Most business screens remain mock/unwired; navigation paths and end-to-end acceptance workflows are incomplete.
3. PRD §23 conflicts with §§51–58 about receivables MVP scope; reminder delivery is also incomplete.
4. REAL/double money storage needs a documented currency-precision decision and broader arithmetic tests.
5. Local backups remain unencrypted and login sessions are process-local.

## Mission 02 backend audit update

Updated 2026-10-15. The audit is recorded in `docs/agent/BACKEND_AUDIT.md`; no production application code or business data was changed. One test-only file was added using an in-memory database.

- Classified all 58 numbered PRD sections; no overall completion percentage was inferred. The PRD conflicts on customer/credit MVP scope (§23/final scope versus §§51–58).
- Confirmed P0 risks: `BackupService.restoreBackup` accepts any nonempty file and copies it over the active DB; `AuthService.hashPin` stores reversible fixed-prefix Base64.
- Confirmed additional gaps: unvalidated sale/purchase amounts and quantities, public repository write paths that bypass ledger reversals, no opening/bank ledger treatment, reminders marked sent without delivery, incomplete customer collection receipts/voiding, and a transaction history repository that omits cash/stock and ignores the product filter.
- At the Mission 02 checkpoint, Codebase Memory contained 1,587 nodes / 4,890 edges after indexing the audit test. Dart call edges remain heuristic and were checked against source.
- Repeated `flutter doctor -v`, `flutter pub get`, and the new focused Flutter test did not return output in the current tool session; they remain unverified. `dart analyze lib` printed 32 info lints then exited due denied Dart telemetry file access. Prior baseline remains: doctor/pub-get passed; `dart analyze lib` had no warnings/errors; `flutter analyze` exited for those info lints; the only widget test failed on the splash screen's pending two-second timer.
- `test/backend_integrity_audit_test.dart` covers one cash sale and an insufficient-stock rollback with `NativeDatabase.memory()`. Its test command has no result yet; do not count it as passing.
- Next task is safe backup restore hardening (see `docs/agent/NEXT_TASK.md`), followed by versioned PIN KDF migration.

## Git baseline proposal

Before establishing version control, review local database/backup locations, ignored/generated content, and any secrets. Then decide which local data stays outside the repository and create an explicit ignore policy. Commit a reviewed source-and-document baseline only after that inventory. This proposal does not initialize Git.

## Mission 03 UI foundation checkpoint

Updated 2026-10-15. Added the Loop 1 design system and responsive shell in `lib/core/theme/` and `lib/core/widgets/`; no feature-level backend workflow was wired. The complete verified inventory is 37 screens across 19 feature folders and is documented in `docs/agent/UI_UX_PLAN.md`.

- Added `AppTokens`, updated the compatible `AppColors` palette and Material 3 theme, restyled shared states/summary cards, and retained the five GoRouter shell destinations with a bottom bar on narrow widths and a rail at 840 logical px and above.
- Added `test/design_system_test.dart`. Nine focused checks now pass, including amount contrast/text scaling, low-stock contrast, Dashboard layout at 320×700/390×844/1024×900 and at 2× text, and production-route validation for all five shell destinations plus scanner navigation. The contrast, default-size overflow, and enlarged-text overflow regressions were observed before their fixes.
- `dart format` on changed Dart sources: passed.
- `dart analyze lib`: exit 0 with 31 info-level lints and no warnings/errors. `flutter analyze`: exit 1 with those same 31 infos and no warnings/errors.
- Full `flutter test`: exit 1. All nine UI tests pass; both backend integrity tests fail because `sqlite3.dll` is not available to the Windows test runner; the existing `WmApp smoke test initializes` still fails on Splash's pending two-second timer.
- Dashboard summary cards and inventory overview were adjusted for phone widths and enlarged text without adding providers or changing placeholder data/actions; widget layout checks pass at 320×700, 390×844, 1024×900, and 390×844 with 2× text.
- No platform build or actual app screenshot was performed. The earlier doctor result reports missing Android SDK and Windows C++ workload; `flutter devices` lists Windows/Chrome/Edge, but web is not an equivalent runtime for this app's native SQLite persistence.
- Codebase Memory was re-indexed after the final responsive source changes: 1,602 nodes / 4,937 edges. It excludes `docs` and partially parses lines 6 and 8 in `android/settings.gradle`.
- Loop 2 remains blocked by the unresolved backup-restore and PIN P0 findings, setup persistence, route protection, and unverified dashboard data. Keep safe backup restore as the next implementation task.

## Mission 04 backup-restore safety checkpoint

Updated 2026-10-15. The P0 restore finding is repaired in source and covered by temporary-database tests. No real business database or backup was opened or changed.

- `BackupService.validateBackup` opens only the candidate in read-only mode and checks SQLite integrity, foreign-key violations, the candidate's `PRAGMA user_version`, and the complete table/index/trigger/view SQL signature against a fresh in-memory `AppDatabase` schema. It also checks all 21 Drift table names and expected columns. This rejects missing primary/unique constraints and unexpected database triggers.
- `restoreBackup` copies the selected file into a staging file beside the active database, validates that staged copy, closes the active Drift instance, saves the previous database for rollback, atomically renames the staged file into place, reopens and verifies it, and restores/reopens the previous file if replacement or reopen fails.
- `AppDatabaseLifecycle` owns the current Drift instance. Riverpod watches its state, so repositories and services receive the reopened instance after a successful restore.
- Backup and restore outcomes are written to `developer.log` using fixed outcome messages; selected file paths, database contents, PINs, and financial values are not included.
- `sqlite3` remains at locked version 2.4.5; it is now an explicit direct dependency. No database schema, money representation, or other dependency version changed.
- `test/backup_service_test.dart`: 13/13 pass, including missing/empty/non-SQLite/truncated files, unsupported version, missing tables/columns/primary and unique constraints, an unexpected cash deletion trigger, unchanged active data on rejection, successful close/reopen, and rollback after an injected reopen failure.
- `test/backend_integrity_audit_test.dart`: 2/2 pass with the local SQLite DLL available to the Windows test process; its database remains in-memory.
- Full `flutter test`: 24 pass, 1 existing failure (`WmApp smoke test initializes`) because Splash leaves its two-second timer pending at teardown. Backend tests ran with temporary test-only SQLite DLL resolution and used in-memory or temporary databases.
- `dart analyze lib test`: exit 0 with 31 existing info-level lints and no warnings/errors. `flutter analyze`: exit 1 because of the same 31 infos and no warnings/errors.
- The backup test uses Windows' system `winsqlite3.dll` override because a plain Flutter test host does not load the packaged SQLite plugin. This is test-only; the application still uses the existing `sqlite3_flutter_libs` runtime.
- Codebase Memory was re-indexed after the final validator changes: 1,621 nodes / 5,001 edges. It excludes `docs` and partially parses lines 6 and 8 in `android/settings.gradle`.
- The workspace still has no Git repository; none was initialized. Android/Windows application builds and real-device restore behavior were not tested.

The remaining P0 is admin PIN protection and legacy migration. Keep broad UI integration gated on that task plus setup persistence, route protection, financial validation, and dashboard data readiness.

## Mission 05 Flutter web MVP checkpoint (2026-10-16)

The approved web MVP now builds and runs locally. Native SQLite, repositories, services, and schema remain in place; the browser uses its own persistent database per origin/profile. No cloud sync or business-screen wiring was added beyond the Backup & Restore screen.

- `lib/core/database/platform_connection_web.dart` loads the bundled `sqlite3.wasm`, opens `IndexedDbFileSystem`, and creates Drift `WasmDatabase` directly in the page. The Drift worker probe stalled in the tested Chromium environment, so the web connector uses the main-thread IndexedDB VFS. It sets `unsafeIndexedDb` and the app shell displays the single-tab warning.
- Portable backups use `.wmbak`, UTF-8 JSON (`format: wm_app_backup`, `formatVersion: 1`, schema version, UTC export time, and all 21 table snapshots). Import validates before confirmation and replaces rows in one transaction. The native integrity-checked `.db` restore path remains available on IO platforms.
- Browser storage and private-browsing data-loss guidance is shown in Backup & Restore. Clearing site storage can permanently erase local browser data. Browser profiles remain independent; there is no sync.
- Focused regression tests: 33/33 passed across web storage policy, design/layout and routing, portable backup, native restore, and Backup & Restore widget behavior.
- Browser smoke harness passed data retention across close/reopen and a full page reload using IndexedDB. It removed its uniquely named smoke database. The actual app loaded the Setup Business route and the Backup & Restore route; browser console inspection found no errors.
- `flutter build web`: passed in 251.1 seconds. The local server serves `sqlite3.wasm` with `application/wasm`.
- `flutter test`: 34 passed, 3 failed. Two backend integrity tests could not load `sqlite3.dll`; the existing `WmApp smoke test initializes` fails because Splash leaves a two-second fake timer pending. The focused tests above passed.
- `dart analyze lib test`: reported 40 info-level lints and no warnings/errors, then exited nonzero because Dart could not update its telemetry session timestamp under `C:\Users\DEEL\AppData\Roaming\.dart-tool`. One info lint is `avoid_web_libraries_in_flutter` in the web download adapter.
- Live preview: `flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8765`, at `http://127.0.0.1:8765`. Ports 8080 and 8081 returned Windows bind error 10048; 8765 succeeded. Keep the process session alive when handing off.
- The workspace still has no Git repository. Temporary worker/IndexedDB diagnostics remain preserved under `web/` and `.superpowers/sdd/`; do not treat them as product workflows.

The browser database and portable backup paths are verified for the bounded MVP. The app's business setup is still not persisted and most business screens remain placeholders. Continue with the P0 admin PIN KDF and safe legacy migration before broad UI integration.

## Mission 06 premium mobile UI checkpoint (2026-10-16)

The presentation-only pass refined the shared light theme and responsive shell, and redesigned Dashboard, Inventory, and Product list surfaces. The Dashboard has six primary quick actions and Scan in its header; Inventory keeps Scan in its app bar. Preview-only figures and rows remain clearly labeled. The global shell scanner FAB was removed because browser rendering showed it covering list content.

- Focused design-system suite: 15/15 pass. Full `flutter test --no-pub --reporter expanded`: 40 pass, 3 baseline failures (two backend integrity tests cannot load `sqlite3.dll`; the splash smoke test leaves a two-second fake timer pending).
- `dart analyze lib test`: exit 0 with 37 info-level lints and no warnings/errors. `flutter analyze`: exit 1 with 38 info-level lints and no warnings/errors.
- Browser visual QA covered Dashboard, Inventory, and Product list at 390×844. The final Dashboard shows the scanner header action and six primary actions. Native builds were not run because mobile toolchains are unavailable.
- Details and screen scope: `docs/agent/UI_REDESIGN_PROGRESS.md`. Most business screens remain mock/unwired. No service, repository, database, web storage, or business-rule changes were made in this UI task.

The next bounded task remains the P0 salted/versioned admin PIN KDF with safe legacy migration. Do not begin broad business UI wiring before that and the existing setup/access/accounting blockers are addressed.

## Current Mission 04 continuation checkpoint (updated 2026-10-27)

The latest bounded loop wires receipt history to the saved Drift rows through a live repository stream. Receipt-number search, newest-first order, saved amount/type/date display, actual-ID navigation, and loading/empty/no-match/error/retry states are covered. The receipt-list and existing receipt-preview suites pass 5/5 each with in-memory data; changed-file analysis reports no issues and formatting is clean. No financial writes, receipt creation/numbering, schema, or dependencies changed. `flutter build web --no-pub` passed in 211.5s; the localhost app shell, `main.dart.js`, and `sqlite3.wasm` each return HTTP 200.

Next bounded task: make the splash minimum display delay deterministic/injectable and cover successful setup/login routing, storage failure/retry, and disposal without real storage.

### Completed bounded loop: splash startup stability (A-04, 2026-10-27)

The splash minimum display delay is injectable and still defaults to two seconds; its existing timer cancellation remains in place. Five tests pass for the default, incomplete setup, configured setup with an admin, configured setup without an admin, and disposal before the delay. The storage failure/retry test and app smoke test pass. Targeted analysis has no warnings/errors and eight info-level const-style hints in the unchanged splash layout; formatting is clean. `flutter build web --no-pub` passed in 226.4s, and the localhost app shell, compiled program, and SQLite WASM return HTTP 200.

Next bounded task: replace the static purchase list with persisted purchase history, supplier names, loading/empty/error/retry states, and transaction-detail navigation.

### Completed bounded loop: purchase history list (A-03, 2026-10-27)

Purchase history streams saved purchases joined to supplier names, sorted newest first. Rows show purchase date, total, status, and voided state; search covers supplier names and notes, and saved purchase IDs open the existing transaction detail route. Five in-memory widget tests pass; purchase form regression passes 16/16 and purchase detail regression passes 2/2. Targeted analysis reports **No issues found**, formatting is clean, and `git diff --check` exits 0. `flutter build web --no-pub` passed in 254.5s, and the localhost shell, `main.dart.js`, and SQLite WASM return HTTP 200.

Next bounded task: replace the static sales list with saved sale history, visible payment/void status, search, and transaction-detail navigation. Keep the Credit Sale placeholder unresolved until the PRD scope conflict is decided.

### Completed bounded loop: sales history list (A-03/A-08, 2026-10-27)

`SaleRepository.watchAllWithCustomers()` now left-joins saved sales with optional customers and streams newest-first rows through an auto-disposed Riverpod provider. `SaleListScreen` replaces sample entries with saved customer/type, date, total, effective payment status, and visible void state; search covers customer name, notes, and sale ID, and each row opens transaction detail with the saved sale ID. Loading, empty, no-match, error/retry, live update, and both existing create-choice routes are covered. The Credit Sale placeholder and service behavior were left unchanged.

Verification: the new in-memory widget suite passes **4/4**; sale form/transaction regressions pass **23/23**; sale/purchase detail variant regressions pass **2/2**. Targeted analysis on the five changed Dart files reports **No issues found**. The formatter reports **0 changed files**; its standalone process exits 1 after a sandbox-denied Dart telemetry timestamp update. `git diff --check` exits 0 (Git prints line-ending notices). `flutter build web --no-pub` passes in **297.3s**; `/`, `/main.dart.js`, and `/sqlite3.wasm` return HTTP 200 at `http://127.0.0.1:9010/`. No schema, dependency, financial-write, or business-data changes were made.

At the time of this earlier sales-history checkpoint, A-14 had not yet been implemented; that proposed task is superseded by the latest completed-loop record above.

### Completed bounded loop: Product Details related names (A-06/A-07, 2026-10-27)

Added repository-backed category-by-ID and supplier-by-ID providers. Product Details now displays saved category/supplier names instead of IDs, shows `Loading...`, `Unavailable`, or `Unknown supplier` when lookups are unresolved, and omits rows when the product has no relation. Existing product/variant/stock workflows are unchanged.

Verification: product management tests pass **17/17** and stock/variant regressions **9/9**. Targeted analysis on the changed screen, provider, and product test reports **No issues found**. The expanded four-file analysis found only two existing info-level `use_super_parameters` hints in the unchanged stock test and no warning/error diagnostics. Formatting reports **0 changed files**; the standalone formatter exits 1 after a sandbox-denied Dart telemetry timestamp update. `git diff --check` exits 0. The web build passes in **248.3s** and the localhost app shell, `main.dart.js`, and SQLite WASM return HTTP 200. No schema, service, dependency, or business-data changes were made.

The latest full `flutter test --no-pub --reporter expanded` run passes **284/284** across the combined state. No user business database or backup was used.

At the time of this earlier Product Details checkpoint, A-14 was still proposed; that status is superseded by the latest completed-loop record above. Automatic WhatsApp delivery remains out of scope.

### A-08 money precision boundary verified (2026-10-27)

Current source stores money as SQLite `REAL`/Dart `double`, rounds through `roundMoney` to two places, and formats two places by default. Setup accepts a free-text currency label; it does not define ISO minor-unit precision. This is current behavior, not approval for zero-/three-decimal currencies. Supported currencies and any exact-money representation migration remain product decisions. `DECISIONS.md` now records the scope and migration implications; no monetary code or stored data changed.
