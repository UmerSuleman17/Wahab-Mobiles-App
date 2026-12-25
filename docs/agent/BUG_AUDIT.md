# WM_APP Mission 04 Bug Audit

**Updated:** 2026-10-27
**Scope:** Source-verified Mission 04 repair checkpoint. This is an incremental audit, not a claim that every screen or control has been re-audited or repaired. The full 58-section matrix remains in `COMPLETION_AUDIT.md`; `UI_UX_PLAN.md` contains a historical 37-screen baseline, not a current route inventory.

## Completed loop: scanner lookup and navigation

| Area | Status | Evidence / remaining issue |
|---|---|---|
| Manual Entry | Verified in widget tests | Opens a barcode/SKU form; real repository lookup is covered by a separate in-memory provider test. |
| Existing product/variant result | Verified in widget/provider tests | Product-level lookups remain supported. Variant SKU/barcode results display exact identifiers, stock, and selling price; Stock In/Out preselect the matched variant. |
| Camera event routing | Verified with fake `MobileScannerPlatform` | Repeated events while lookup is in progress are suppressed. Physical device permission, hardware, pause/resume, and permanent-denial behavior are not verified. |
| Unknown barcode | Verified in widget tests | Add Product receives the decoded barcode in its field; Scan Again returns to the camera. Product save now persists through `ProductService` and is covered by product-management tests. |
| Product details | Verified against provider-backed product/history state | Fake product values and sample history are removed. Category/supplier names were added in the later Product Details relation-name loop; see the current Mission 04 checkpoint. |
| Add-to-sale handoff | Implemented | A sales-origin scan returns the recognized product and exact optional variant to the still-mounted sale form; focused tests cover manual handoff, repeated camera detections, and service submission. Physical camera hardware remains unverified. |

## Confirmed remaining product defects

- General Product / Mobile Phone type and optional brand/model/RAM/storage/color fields are stored and shown in Add/Edit and Product Details. The additive v1-to-v2 migration defaults legacy rows to General. Default-variant metadata mirrors the legacy product fields; additional variants can carry their own specifications and identifiers.
- Schema v3 creates one default variant per product and links stock/sale/purchase rows to variant IDs. Product Details supports variant creation, metadata edits, and safe removal. Cash-sale, purchase, scanner Stock In/Out, sales-origin Add-to-Sale, and sale/purchase void reversals carry exact variants. Mission 04 defines safe voiding and traceability, but no separate partial-return workflow; the audit found existing void paths satisfy the specified reversal behavior. Report movement and valuation rows are variant-labeled.
- Stock In, Stock Out, Stock Adjustment, cash-sale, and purchase lines now select variants and call the existing transactional services. Scanner lookup also preserves a scanned variant ID into the Stock In/Out selectors.
- The Settings and payment-method workflows require the audit described by the Mission 04 matrix; no completion claim is made here.
- Physical Android/iOS camera verification is unavailable in the current environment; Flutter reports missing Android SDK/Android Studio and Visual Studio C++ workload.

## Completed loop: variant-aware stock forms and history

- Shared product/variant selection shows loading, retryable error, and empty states plus selected-variant stock and purchase price.
- Stock In/Out submit the selected variant ID through `InventoryService.moveStock`; Stock In defaults to that variant's purchase price, while Stock Out prevents a request above its stock.
- Stock Adjustment requires direction, reason, product, variant, and finite positive quantity, then delegates to `StockAdjustmentService` for atomic ledger/audit handling and configured negative-stock policy.
- Product stock history labels the referenced variant by phone specifications or SKU/barcode and preserves date, reason, and signed quantity.
- Focused widget tests: 9/9; stock-invariant service tests: 14/14; scanner tests: 9/9; full suite: **144/144 passed**. No business data was used.
- Targeted analyzer on the final changed Dart files has no warnings/errors; two informational lints remain on recording test helper constructors. No platform build was run in this loop.

## Completed loop: variant-aware cash sales

- The Create Sale screen now builds a multi-line cash sale from provider-backed products and exact variants. A blank selling-price field uses the selected variant price; each saved line retains the `variantId`.
- Quantity, selling price, and discount are checked against the existing financial service rules. The form calculates rounded totals, accepts optional notes, and keeps the cash-only payment method used by the supported `createCashSale` path.
- The screen submits once through `SaleService.createCashSale`; no service or persistence boundary was bypassed. It retains the cart after service failure and refreshes product, variant, stock-history, and transaction-history state after success.
- Nine widget tests pass; the existing non-default sale/void service regression passes; the full suite passes **153/153**. Targeted analysis reports no issues. No schema, business-data, dependency, or platform build changes were made.
- Credit/receivables remain pending the PRD scope decision; returns and remaining report labels remain open.

## Completed loop: variant-aware purchase entry

- Create Purchase now loads saved suppliers and products and supports multiple exact-variant lines. Blank purchase price defaults from the selected variant; quantity, price, discount, and paid/partial/pending payment values are validated.
- Submission calls the existing PurchaseService. Receipt creation, variant-linked purchase items and stock-in ledger rows, cash outflow, and audit records remain within its atomic Drift transaction. Submitted values are snapshotted; edits and route dismissal are blocked until the transaction completes.
- The UI remains cash-only in this loop because bank/card accounting effects and saved accounts are separate unresolved work. No service, schema, dependency, money representation, or generated file changes were made.
- Fourteen focused widget tests pass; the existing non-default purchase/void regression passes; the full suite passes **167/167**. Targeted analysis reports no issues, and the formatter check changed 0 files. No platform build was run.

## Completed loop: non-default scanner variant matching

- Variant barcode/SKU lookup runs before product-level fallback. The repository trims stored and entered identifiers and compares case-insensitively, including legacy rows whose migrated codes have surrounding spaces.
- Lookup results show the matched variant identity, identifiers, stock, and selling price. Stock In and Stock Out carry the exact variant ID into their selectors.
- Editing the code clears old results/actions; stale async results are ignored; repeated searches invalidate cached lookup state.
- Scanner/provider suite: **16/16 passed**; targeted analysis: no issues; full Flutter suite: **174/174 passed**. Tests use in-memory data. `git diff --check` passed; no platform build was run. Formatter found 0 files to change before the AppData telemetry timestamp access denial.
- Remaining scanner gap is physical camera verification. Product returns and variant-aware report labels remain open separately; the saved receipt preview now identifies sale and purchase variants.

## Completed slice: customer collection receipts

- `CustomerPaymentService.recordPayment` creates a customer-payment receipt linked to the payment ID inside the same Drift transaction as the payment, sale balance, cash entry (cash only), and audit.
- The receipt uses the normalized amount and `ReceiptService` resolves customer/method/notes. A bank-method test verifies receipt linkage and data without a cash-ledger row.
- At completion of the receipt-only slice, the focused financial validation suite passed 12/12 and full Flutter suite passed **175/175**. That checkpoint was followed by the void lifecycle below.

## Completed slice: customer-payment void lifecycle

- Schema v4 adds a default-false `is_voided` field and backfills payments tied to sales that were already voided. The v1 migration fixture was extended to include the affected historical tables; v1 and v3 upgrade tests both pass.
- New credit-sale down payments receive linked customer-payment receipts and cash references by payment ID. Individual voiding preserves rows, normalizes legacy fractional amounts before restoring sale balance/status, reverses cash once, and writes an audit event. Legacy down-payment cash references to the sale ID are still handled.
- Sale void marks its linked payments voided. Customer-payment receipts and transaction history report the void state; payment aggregation excludes voided rows. Transaction history excludes reference-linked cash reversals so it does not duplicate the corresponding voided payment.
- Portable backup tests verify the void flag, amount, and receipt link survive export/restore. Financial (18/18), transaction history (3/3), migrations (2/2), and backup (6/6) focused suites pass; targeted analysis reports no source issues, with the known external AppData telemetry diagnostic. Full Flutter suite: **183/183 passed**.
- Two read-only review passes found four edge cases; each has a regression test and fix, and final review found no remaining concrete issues. All database fixtures are temporary or in-memory. No business data or dependency changes were introduced for this slice.

## Completed loop: product form persistence and catalog list

- Add/Edit Product reads the selected product, uses `ProductService.create/update`, and preserves scanned barcode prefill. It exposes only saved category and supplier records; category/supplier creation remains separate.
- Product list rows come from the repository and support name/SKU/barcode search with loading, error/retry, and empty states.
- Widget tests verify create/edit service calls and input validation; repository and pre-existing ProductService tests verify persistence, duplicate handling, and ledger/audit invariants.
- Product Details now lists/adds/edits variants and safely removes unused non-default variants. Cash-sale, purchase, non-default barcode/SKU scanner matching, and scanner-origin Add-to-Sale were completed in subsequent loops; returns and remaining report labels are still open.

## Completed loop: mobile product fields and additive schema migration

- Drift schema v2 adds product type plus optional brand, model, RAM, storage and color. Schema v3 creates a default `ProductVariant` and links existing stock, sale, and purchase history while retaining product IDs, financial values, receipt IDs, category/supplier links, image, notes, and timestamps.
- Add/Edit shows phone-only fields for Mobile Phone, clears them to null for General, and restores them while editing. Product Details displays saved mobile fields; catalog search includes brand/model.
- The v3 normalized variant migration, history links, and Product Details variant list/add/edit/safe-removal UI passed in the earlier 134/134 full-suite run. Stock forms and history now have variant selection/labels; cash-sale and purchase lines, non-default barcode lookup, and sale/purchase receipt labels have since been implemented. Variant-aware returns and report labels remain open.

## Completed slice: saved receipt preview and variant identity (2026-10-27)

- Replaced the hardcoded sample receipt with a `ReceiptService`-backed preview using the saved business, receipt, party, amount, payment method, void state, and receipt settings.
- Sale and purchase receipt queries now return the exact linked `ProductVariant`; the preview shows its RAM/storage/color/SKU or barcode identity using the existing label formatter.
- Receipt service/provider/widget and variant-mutation tests pass. A red regression proved the issue, and the fix locks variant identity fields after any linked stock/sale/purchase history while allowing price/minimum-stock changes. The combined stock-invariant, variant metadata, and receipt suites pass 30/30; the full suite passes 190/190. Targeted analysis reports no source diagnostics before the known AppData telemetry timestamp denial. No schema, financial ledger, backup, dependency, or money representation changes were needed.
- `flutter build web --no-pub` passes after this screen change; the local preview at `http://127.0.0.1:8080/` returns HTTP 200. Print/share output and variant-aware report grouping remain separate work.

## Verification snapshot

- Product form/migration tests: 13/13 passed; product/scanner/design integration suites: 31/31 passed at that earlier checkpoint.
- Full Flutter suite at the current checkpoint: **167/167 passed**.
- Targeted analysis of the three changed purchase Dart/test files reports **No issues found**. No full-repository analysis or platform build was run for the purchase loop.
- `flutter build web --no-pub`: passed in 103.0 seconds; localhost server PID 1320 returned HTTP 200.
- The web build/preview predates the latest stock and purchase form UI changes and was not rerun here. The purchase-loop format check reported 0 changed files.
