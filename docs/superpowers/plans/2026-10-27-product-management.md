# Product Catalog Persistence Repair Plan

> Execute inline with the user's existing preference. Keep this as one bounded catalog loop; use tests before implementation and preserve the active offline database.

**Goal:** Make the existing Add/Edit Product form persist through `ProductService`, make edits load persisted values, and make the product list show searchable saved products instead of examples.

**Architecture:** Keep SQLite access in repositories, business validation and stock history in `ProductService`, and async state in Riverpod providers. Initial and edited quantities must continue to use the ledger-backed service. No direct repository quantity writes, schema edits, dependency changes, or generated-code changes in this loop.

**Acceptance criteria:**

- Create validates and persists required product name/prices and optional SKU, barcode, category, supplier, notes, stock and minimum stock.
- Scanned barcode prefill remains intact.
- Edit loads the actual row and preserves all unchanged fields.
- Quantity edits record stock history through `ProductService`.
- Duplicate SKU/barcode and invalid values show useful errors without losing the form.
- The product list shows saved rows, supports search, and has honest loading/error/empty states.
- Tests use only `NativeDatabase.memory()` and do not use business backups.

## Tasks

1. [x] Add failing widget tests for create, edit/prefill, validation, list search/empty state, and repository barcode lookup.
2. [x] Add product-list and category/supplier lookup providers using existing repositories.
3. [x] Implement form controllers, edit loading, validation, save/error/success handling through `ProductService`.
4. [x] Replace hardcoded product preview rows with repository-backed catalog state and search.
5. [x] Run focused product/scanner/design tests (30/30), targeted product analysis (clean), full suite (112/112), and web build (passed).

**Coverage note:** Existing ProductService tests cover duplicate identifiers and atomic ledger/audit behavior. This widget loop uses a recording ProductService for form submissions; it does not directly exercise a duplicate-error message or a DB-backed form-to-service write end-to-end.

## Out of scope for this loop

Mobile Phone / General Product type and specification fields, variant schema/migration, variant-aware purchases/sales/history/reports, stock-form persistence, image upload, and category/supplier creation remain separate work. Design the variant migration before adding any variant-level stock fields. Do not claim Mission 04 complete after this loop.
