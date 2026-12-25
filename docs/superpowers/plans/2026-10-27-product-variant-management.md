# Product Variant Management Plan

**Goal:** Let the user list, add, edit, and safely remove unused variants from Product Details while preserving independent variant stock and all transaction history.

**Scope:** Variant metadata and opening stock only. Subsequent work wires variant selection into stock, sales, purchases, scanner, receipts, and reports.

**Architecture:** `ProductVariantService` owns validation, audit, code uniqueness, and transactional orchestration. `ProductVariantRepository` owns variant queries and persistence. Opening quantity is recorded through `Ledger.moveStock` in the same database transaction. UI state is provided through Riverpod and edited from Product Details.

## Acceptance Criteria

- A product detail view lists its default and additional variants with specs, identifiers, price, and quantity.
- A user can add and edit RAM, storage, color/option, SKU, barcode, purchase/selling price, and minimum stock.
- Optional opening quantity on create goes through the stock ledger and updates aggregate product quantity atomically.
- Editing variant metadata cannot mutate quantity.
- Default variants cannot be removed. An additional variant cannot be removed while it has stock or any stock/sale/purchase history; no financial or ledger history is physically deleted.
- SKU and barcode are trimmed and unique case-insensitively across products and variants.
- Focused temporary-database service tests and widget tests cover the changed behavior; full Flutter suite, targeted analysis, web build, and diff checks are run.

## Steps

- [x] Add service tests for validation, metadata updates, opening-stock ledger writes, identifier uniqueness, and safe removal.
- [x] Add service/repository APIs and transactional implementation.
- [x] Add Riverpod providers and the Product Details variant list/editor.
- [x] Add widget coverage for list, create/edit, errors, and safe removal affordances.
- [x] Run focused/full tests, targeted analysis, web build, and diff checks; update agent checkpoints.
