# Scanner Lookup and Navigation Repair Plan

> **For agentic workers:** Execute inline with the user's existing native execution preference. Use TDD for each behavior and run the full suite before reporting the loop complete.

**Goal:** Make camera scans and Manual Entry resolve products by barcode or SKU, show real product details, offer contextual navigation for known products, and route unknown codes to Add Product with the code prefilled.

**Architecture:** Keep database access in `ProductRepository`, expose lookup/detail reads through Riverpod providers, and keep scanner lifecycle/navigation in presentation code. Reuse the existing `/products/add` route and add a barcode query parameter; do not change the database schema or product/stock financial rules in this loop.

**Tech Stack:** Flutter, Riverpod, GoRouter, Drift, `mobile_scanner` 5.2.3.

**Spec:** Mission 04 phases 2–3 and the product/detail/navigation requirements in `PRD/PRD_APP.txt`.

## Global Constraints

- Preserve the existing offline-first Flutter/Riverpod/Drift architecture.
- Use only in-memory or temporary databases for tests; never use user business data.
- Do not reset databases, change schema, or add dependencies in this loop.
- Do not claim physical camera behavior verified without a compatible device.
- Keep all existing uncommitted workspace changes; do not commit unrelated changes.

## Review Focus

- Empty or whitespace-only manual codes must produce a clear validation message and no lookup.
- Barcode and SKU matching must use actual stored rows, including case-insensitive matching.
- Unknown codes must be URL-encoded and prefilled in Add Product.
- Repeated camera events must not create repeated dialogs or transactions.
- Camera permission/platform failures must leave Manual Entry usable.

---

### Task 1: Scanner lookup and manual-entry loop

**Files:**
- Modify: `lib/features/scanner/presentation/scanner_screen.dart`
- Create: `lib/features/scanner/providers/scanner_providers.dart`
- Modify: `lib/features/products/presentation/product_detail_screen.dart`
- Create: `lib/features/products/providers/product_providers.dart`
- Modify: `lib/features/products/presentation/add_edit_product_screen.dart`
- Modify: `lib/core/routing/app_router.dart`
- Test: `test/scanner_screen_test.dart`

**Interfaces:**
- Scanner lookup consumes `ProductRepository.getByBarcode` and `getBySku` through `productRepositoryProvider`.
- Product details consume `productRepositoryProvider.getById(productId)` through a family provider.
- Unknown-code navigation uses `/products/add?barcode=<encoded-code>`; Add Product initializes its barcode field from that query.

- [x] **Step 1: Write tests** for manual-entry availability, barcode/SKU results, unknown-code prefilling, camera lookup, duplicate suppression and product details. The real repository lookup uses an in-memory database; UI tests override providers and use a fake `MobileScannerPlatform` to avoid doing native DB work inside Flutter's fake-async widget zone.
- [x] **Step 2: Run the red test** and confirm the current Manual Entry no-op fails.
- [x] **Step 3: Add Riverpod lookup/detail providers and scanner result behavior** with a single in-flight scan guard and explicit validation, error, not-found and found states.
- [x] **Step 4: Connect product details and barcode prefill** to existing routes; expose View Product, Stock In, Stock Out and Edit routes for known products, plus Scan Again for unknown codes.
- [x] **Step 5: Run focused scanner tests, format changed Dart files, full analysis, and the full Flutter test suite.** Focused scanner tests passed 9/9; the full suite passed 106/106. Full analysis found 38 info-level lints and no warnings/errors; targeted analysis of changed files reported no issues. Flutter 3.24.5 returned exit 1 for full-analysis info findings.

The Add Product form's save/edit operation, physical camera behavior, stock-in/out persistence, variants, and sales-origin handoff are separate loops; this plan must not describe them as complete.
