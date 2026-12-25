# Decisions and constraints

Updated 2026-10-27. This records verified constraints and later user decisions; historical bootstrap decisions are retained below.

## Existing product constraints

- Keep the initial app offline-first and scoped to one local business/admin.
- Do not introduce cloud sync or multi-user behavior without a product decision.
- Continue with Flutter, Riverpod, Drift/SQLite, repositories, services, and presentation layers already in the project.
- Preserve financial history and perform compound business writes atomically.

## Decisions still needed

- Supported currencies and their precision, including whether the long-term persisted representation should use integer minor units or another exact decimal approach.
- Git initialization and local-data exclusion policy. The repository had no .git directory; this mission only asked for a proposal, so none was created.

## Current money precision boundary (verified 2026-10-27)

- Persisted money columns use SQLite `REAL`, and business models use Dart `double`.
- `roundMoney` rounds to two decimal places. `CurrencyFormatter` also defaults to two display decimals and a `PKR` symbol; setup stores the currency as free text and does not attach an ISO minor-unit scale. Receipt preview uses the saved currency label but also formats two decimals.
- Therefore, the current calculation/display behavior is two-decimal only. The app has no verified whitelist or currency-specific precision support; a currency string accepted by setup does not establish support for zero- or three-decimal currencies.
- Do not change stored representation or rounding until the business selects supported currencies and their scales. A future move to integer minor units or exact decimal values needs a versioned conversion for all money columns, calculations, receipts, reports, backup snapshots/imports, and cash reconciliation. Preserve existing two-decimal amounts and transaction history in that migration; do not silently reinterpret REAL values.

## Mission 05 decisions (2026-10-16)

- **Web persistence:** each browser profile keeps an independent same-origin SQLite database in IndexedDB through `sqlite3.wasm` and `IndexedDbFileSystem`. The MVP has no cloud sync or cross-device sharing. Because the selected `unsafeIndexedDb` VFS does not coordinate concurrent tabs, the app warns users to keep one tab open.
- **Portable backup:** new `.wmbak` exports use format version `2`: an Argon2id-derived key (19,456 KiB memory, 2 iterations, parallelism 1, 32-byte key) encrypts the version-1 logical JSON snapshot with AES-GCM. Require a 12-character passphrase, use fresh salt/nonce, and never store the passphrase. Keep version-1 plaintext imports readable with a clear warning before replacement. Validate every table/column/row before confirmation and restore within one transaction. Keep the native `.db` validator and safe replacement lifecycle unchanged.
- **Browser data safety:** clearing site storage may permanently erase a browser profile's database. The backup screen warns about storage clearing and private browsing and encourages secure manual exports. No automatic synchronization is introduced.
- No schema, money representation, or native business-service rules changed for web support. `file_picker` 8.0.3 was added directly without upgrading existing locked dependencies.
- Portable backup v2 changes only the `.wmbak` envelope; the inner schema snapshot and restore transaction are unchanged. The full suite still needs rerunning, and native printer/share/platform acceptance is separate.

## Mission 07 authentication decision (2026-10-25)

- **Credential KDF:** use Argon2id from `cryptography` 2.9.x, with 19,456 KiB memory, 2 iterations, parallelism 1, and a 32-byte digest. Generate a fresh 16-byte salt for each PIN using the platform secure random source. This follows OWASP's Argon2id baseline and avoids implementing cryptographic primitives in application code. The library supports Android, iOS, Windows, and web with pure-Dart fallback; it requires no native plugin.
- **Credential record:** store `argon2id$v=19$m=19456,t=2,p=1$<base64url-salt>$<base64url-digest>`, with Base64URL padding omitted. The format carries algorithm/version/parameters so it can be parsed and upgraded deliberately. Compare derived bytes using the cryptography package's constant-time byte equality helper.
- **Legacy migration:** the old value is Base64 of UTF-8 `wm_salt_<PIN>`. Accept it only after exact successful authentication; create the new salted record and update the existing admin row in a Drift transaction. A failed PIN or malformed versioned record must not mutate credentials. The existing `pinHash` TEXT column is sufficient; this decision does not require a schema migration.
- **PIN rules:** enforce the UI's documented 4–6 ASCII decimal digits in the service for creation and change. Keep login compatible with valid legacy PINs that satisfy those rules.
- **Local retry throttling:** persist consecutive failed attempts in the existing app-settings table (no schema change). After 5 failures, block attempts for 30 seconds; double the wait after each further failed attempt, capped at 15 minutes. Clear the counter only after successful authentication or PIN replacement. This slows guessing through the UI but does not protect against an attacker who can edit the local database directly.
- **References:** [OWASP Password Storage Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html); [Dart cryptography package](https://pub.dev/packages/cryptography).
- This dependency is an intentional security addition, not an upgrade of existing dependencies. Keep Android/iOS/web behavior covered before release; measure mobile/web latency after implementation.

## Mission 04 approved additions (2026-10-27)

- The user approved adding mobile-specific product attributes, normalized product variants, Cash/Credit Card/Bank Transfer methods, reusable saved bank accounts, and improved expense-purpose workflows. These are recorded as additions in `PRD/PRD_ADDENDUM_MISSION_04.md`; they are not silently folded into the original 58-section PRD.
- The v3 normalized variant migration and history backfill are implemented and covered by temporary-database tests. Default variant identity is preserved; opening quantities use the atomic stock ledger; only unused, zero-stock, non-default variants with no stock/sale/purchase references may be removed. Variant metadata is managed from Product Details; business transaction selectors and presentations remain future work.
- General Product variants are distinguished by SKU/barcode; Mobile Phone variants may additionally use RAM/storage/color. Do not collect IMEI/serial data without a separate privacy/retention decision.
- Keep noncash payment effects separate from the physical cash drawer. The storage and backup handling for saved account identifiers is now implemented as recorded below. Bank/card settlement and balance posting still need a product decision; do not alter REAL/double money representation without a documented precision decision.
- Mission execution is proceeding in bounded inline loops. The completed scanner, product, migration, and variant-management slices do not satisfy or preempt remaining stock/sale/purchase integration, payment, expense, Settings, platform, or release-acceptance work.

## Mission 04 customer-payment void behavior (2026-10-27)

- Schema v4 adds a false-by-default customer-payment void flag and migrates rows linked to sales already marked void. Payment and receipt rows are retained; void is an auditable state change.
- A customer-payment void runs in one Drift transaction, restores its active credit sale with the established two-decimal rounding convention, reverses linked physical cash, and marks receipt/history state void. Noncash methods never create physical-cash entries. Voided collections are excluded from active received totals.
- Credit-sale down payments use a separate linked collection receipt and payment-ID cash link. For legacy down payments whose cash entry references the sale ID, the void path recognizes that historical pattern. Positive legacy sub-cent amounts can be voided while their normalized balance/cash impact remains zero.
- These lifecycle changes do not resolve the customer/credit scope conflict and do not add card/bank ledgers or saved-account handling. Continue to keep cash, card, and bank movements distinct; decide and test device-local protection before storing reusable bank details.

## Mission 04 historical variant identity (2026-10-27)

- Receipt previews show the saved sale/purchase line's linked variant identity. To keep older receipts and stock history from changing when a variant is redefined, RAM, storage, color, SKU, and barcode become immutable after any stock, sale, or purchase history exists for that variant.
- Price and minimum-stock edits remain available after history exists. Identity fields remain editable before the first stock or transaction movement. This uses the existing history references and requires no schema migration; a future snapshot design could permit historical identity corrections without rewriting old receipts.

## Mission 04 payment-method foundation (2026-10-27)

- Keep stored enum indexes stable: `cash=0`, `bank=1`, and `other=2`; append Credit Card as index 3. Do not reorder these values or change the money representation without a migration/product decision.
- Display names come from `PaymentMethod.label` so the UI consistently uses “Bank Transfer” and “Credit Card.” Pending purchases show no method as paid; credit-sale collections remain separate payment records so a later method is not misattributed to the original credit sale.
- Sale and Purchase capture Cash, Bank Transfer, Other, or Credit Card. Existing services create physical cash-ledger movements only for Cash. The selected saved account is recorded as attribution on the corresponding Bank Transfer payment row. The user decided not to change bank balances in this MVP; do not add a bank or card settlement/clearing ledger or any physical-cash entry for Bank Transfer. No cloud sync or online banking credentials are allowed.

## Mission 04 cash close integrity (2026-10-27)

- Daily Cash is derived from signed physical cash-ledger entries only. Bank Transfer and Credit Card amounts are not included in drawer expected cash.
- One cash close is stored per local business date. A second count updates that date's existing row, preserving the row identity; the audit event records create versus update and stores the prior values on updates.
- Closing amount validation, rounded expected/count difference, close-row persistence, and audit insertion follow the existing two-decimal money convention and commit in one Drift transaction. Negative and non-finite physical counts are rejected at the service boundary.
- This does not define a settled bank or card-clearing ledger or device-local protection for reusable bank account numbers.

## Mission 04 saved-account storage and backup decision (2026-10-27)

- The user decided that portable backups may include masked bank-account metadata only. Do not export the full account number; users must re-enter it after restoring a backup.
- The full account number is stored through the existing `flutter_secure_storage` plugin; Drift stores only bank name, account holder, masked last-four identifier, optional nickname/branch, and a `requires_reentry` flag. The UI obscures input and displays only masked values. No online banking credential or card data is collected.
- Portable and native restore set every restored account to require re-entry. Schema-v4 native candidates are migrated in a temporary copy before replacement; schema-v4 `.wmbak` files normalize to the current table set with no saved accounts. These paths have temporary/in-memory regression tests.
- The plugin's web implementation uses experimental WebCrypto-backed storage and must run on localhost or HTTPS. Browser storage clearing can erase both the local database and secure values; users are told to keep backups.
- Bank Transfer account selection and transaction references are implemented in the existing payment forms. The Credit Sale form now records saved customer, variant, down payment, due date, payment method, and optional bank attribution through `SaleService`. Bank balance posting and card settlement/clearing remain out of scope. Keep cash, bank, and card amounts separate.

## Mission 04 Bank Transfer accounting decision (2026-10-27)

- The user chose to record the selected saved bank account on the transaction only. Do not update bank balances, create bank-ledger movements, or create physical-cash entries for Bank Transfer.
- Bank account references are nullable foreign keys on sales, purchases, customer payments, supplier payments, and expenses. Restrict removal of a referenced account and preserve the reference in voided financial history.
- Portable backups may contain masked account metadata and references, but never the full identifier; restored accounts require re-entry. Schema v4 and v5 backups remain importable after the schema v6 addition.

## Customer directory and reminder behavior (2026-11-04)

- In response to the request to complete the code, implementation is proceeding with detailed PRD customer/credit sections 51–58 despite the earlier MVP deferral in section 50. Keep this scope assumption visible until the product baseline is reconciled.
- Customer create/edit requires a nonblank name and phone and writes an audit entry in the same Drift transaction. Customer profiles read saved balances, credit sales, and payment history, retaining voided rows.
- Credit-sale entry reuses the variant-aware sale editor and submits through the existing atomic service. An outstanding balance requires a due date; discounts, received amounts, and bank account attribution are validated before submission.
- WhatsApp reminders remain user-initiated drafts. Opening WhatsApp does not mark a reminder sent and does not invoke any automatic scheduler or API delivery.
- The user-facing reminder template is stored in the existing settings table and is substituted from saved customer, business, and credit-sale values. `[Currency]` is the only currency marker; amount tokens contain no currency symbol to avoid duplicate labels.
- Receivables are reported per credit sale, with status derived from the current due date and balance and sale-date range filters. This does not change ledger or payment semantics and does not resolve the PRD §23/§50 scope conflict.

