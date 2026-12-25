# Variant-Aware Stock Workflows Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan inline. Steps use checkbox syntax for tracking.

**Goal:** Make stock-in, stock-out, and stock-adjustment forms operate on a selected product variant and identify that variant in product stock history.

**Architecture:** Reuse the product and variant Riverpod providers in a shared selector. Keep validation and writes in existing forms/services, with every movement using the existing ledger-backed services. Product Details resolves variant IDs to human-readable labels for history rows.

**Tech Stack:** Flutter 3.24.5, Dart 3.5.4, Riverpod, Drift/SQLite, flutter_test.

**Spec:** `docs/agent/PRODUCT_VARIANTS_DESIGN.md`; requirements in `PRD/PRD_APP.txt` §§7, 9, 10, 17-19 and `PRD/PRD_ADDENDUM_MISSION_04.md` §2.

## Global Constraints

- Keep WM_APP single-admin and offline-first; add no cloud synchronization or dependency.
- Keep persistence in repositories/database code, stock rules in services, and UI state in providers/screens.
- Route all stock changes through the existing ledger-backed services; preserve atomic movements, audit entries, and history.
- Preserve parent aggregate quantities as the sum of variant quantities; never change stock directly in UI code.
- Do not alter SQLite REAL/Dart double money representation or introduce a migration.
- Use temporary/in-memory databases in tests; never use business data.
- Do not stage or commit the existing dirty worktree; it contains prior Mission 04 changes.

## Review Focus

- Product preselection and changing products must select that product’s default variant until the user chooses another; test that the movement stores the chosen variant ID.
- Stock Out rejects quantities above that variant’s stock; downward adjustments follow the existing configured negative-stock policy. Both service paths remain atomic and must leave quantities, history, and audit unchanged on failure.
- Blank Stock In price must use the selected variant’s purchase price; invalid/non-finite or negative entered prices must be rejected.
- General Product and Mobile Phone variants both need readable selector/history labels; test SKU/barcode and phone-spec labels.
- Missing products/variants, provider failures, service errors, and repeat taps must not create a partial or duplicate stock movement.

---

### Task 1: Wire stock forms to real product variants

**Files:**
- Create: `lib/features/inventory/presentation/product_variant_selector.dart`
- Modify: `lib/features/inventory/presentation/stock_in_screen.dart`
- Modify: `lib/features/inventory/presentation/stock_out_screen.dart`
- Modify: `lib/features/stock_adjustments/presentation/stock_adjustment_screen.dart`
- Test: `test/stock_variant_forms_test.dart`
- Test: `test/stock_invariant_test.dart`
- Test: `test/scanner_screen_test.dart` (retain scanner-to-stock preselection coverage after removing the ID placeholder)

**Interfaces:**
- Consume `productListProvider`, `productVariantsProvider(String)`, `inventoryServiceProvider`, and `stockAdjustmentServiceProvider`.
- Stock In/Out call `InventoryService.moveStock` with the selected `variantId`, signed quantity, movement type, unit price, and optional note/reason.
- Stock Adjustment calls `StockAdjustmentService.adjustStock(productId, quantity, increase, reason, notes: ..., variantId: ...)`.
- After success invalidate the product list/detail, selected variant list, stock history, and transaction history providers.

- [x] **Step 1: Write failing widget tests with real product/variant records and a recording service boundary** for all three forms: chosen variant ID/type/delta/price; Stock Out insufficiency; required adjustment reason; Stock In price default; and provider/service error behavior. Existing service tests cover ledger writes, rollback, audit, and parent aggregate invariants.
- [x] **Step 2: Run `flutter test --no-pub test/stock_variant_forms_test.dart --reporter expanded`** and confirm failures are caused by missing product/variant selection, calls, and variant history label.
- [x] **Step 3: Implement a shared product/variant selector** with async loading/error/empty states, navigation product preselection, a visible variant dropdown, and per-variant stock/price display.
- [x] **Step 4: Wire Stock In/Out/Adjustment** to their existing services; validate finite positive quantities and nonnegative finite Stock In price, show service errors, disable duplicate submissions while saving, and invalidate affected providers after success.
- [x] **Step 5: Run the focused widget test file** and confirm the forms send the chosen variant ID and correct movement arguments; a new service regression verifies per-variant ledger/audit/aggregate behavior.

### Task 2: Show variant identity in product stock history

**Files:**
- Create: `lib/features/products/presentation/product_variant_label.dart`
- Modify: `lib/features/products/presentation/product_detail_screen.dart`
- Test: `test/stock_variant_forms_test.dart`

**Interfaces:**
- Consume each history row’s `variantId` plus the current product’s variant list.
- Display a stable readable phone-spec or SKU/barcode label; display “Variant info unavailable” if a historical link cannot be resolved.

- [x] **Step 1: Add a failing Product Details assertion** that a stock movement created against a named non-default variant shows that variant in Stock History.
- [x] **Step 2: Run the focused test and confirm the variant label is absent before the change.**
- [x] **Step 3: Resolve `variantId` to the shared display label** in Product Details history rows without hiding transaction date, reason, or quantity.
- [x] **Step 4: Run `flutter test --no-pub test/stock_variant_forms_test.dart --reporter expanded`.**

### Final verification

- [x] Run `flutter test --no-pub --reporter expanded` and record the exact count: **144/144 passed**.
- [x] Run targeted `flutter analyze --no-pub` on changed Dart files; it reports two informational `use_super_parameters` hints in recording test helpers and no warning/error diagnostics. The earlier full-repo run also reported one test-only unused import (since removed) and info-level lint findings; it was not repeated after that cleanup.
- [x] Run `git diff --check`; inspect the final source/doc diff and confirm no staging, commits, migration, generated-code change, or business database was used.
- [x] Update `docs/agent/DEVELOPMENT_STATE.md`, `NEXT_TASK.md`, `REPAIR_PROGRESS.md`, `BUG_AUDIT.md`, and `COMPLETION_AUDIT.md` with evidence and the next bounded loop.
