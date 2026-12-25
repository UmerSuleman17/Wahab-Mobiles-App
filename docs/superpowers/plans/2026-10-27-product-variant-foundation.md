# Product Variant Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give every existing product one durable default variant and preserve exact variant identity on stock, sale, and purchase history.

**Architecture:** Add a normalized Drift `ProductVariants` table and nullable variant references to existing transaction rows. Migrate legacy products to a deterministic default variant and backfill history; keep `Products.quantity` as the aggregate maintained in the existing transactional ledger. Existing product fields mirror the default variant until a later task adds variant creation and selection UI.

**Tech Stack:** Flutter, Dart, Riverpod, Drift, SQLite.

**Spec:** `docs/superpowers/plans/2026-10-27-mobile-product-fields.md`; `PRD/PRD_APP.txt`; `AGENTS.md`.

## Global Constraints

- Preserve offline-first Flutter/Riverpod/Drift/repository/service/presentation boundaries.
- Keep compound stock, sale, and purchase writes atomic in Drift transactions.
- Preserve historical transaction, receipt, and ledger IDs and rows.
- Retain REAL/double monetary storage and existing business rules.
- Use only in-memory or temporary databases in tests; do not use live business data.
- Do not add dependencies or change unrelated workflows.

## Review Focus

- Existing v1 rows gain mobile fields and default variants without losing values.
- Sale, purchase, and stock history retain product IDs while receiving the correct variant ID.
- A selected variant movement changes only that variant and updates the product aggregate exactly once.
- A variant ID from another product is rejected before the transaction commits.
- Missing default variants on products created by older/direct repository paths are created transactionally.

---

### Task 1: Migrate catalog and history to default variants

**Files:** `lib/core/database/tables/product_variants_table.dart`, `lib/core/database/tables/{sale_items_table,purchase_items_table,stock_transactions_table}.dart`, `lib/core/database/app_database.dart`, generated `app_database.g.dart`, `test/product_schema_migration_test.dart`.

- [x] Write and run a v1 migration test that includes sale, purchase, stock, and receipt history.
- [x] Add default-variant schema and v2-to-v3 migration; preserve all existing identifiers and backfill three history tables.
- [x] Run Drift code generation and the focused migration test (covered by the passing full suite).

### Task 2: Keep catalog writes and stock movements variant-aware

**Files:** `lib/data/repositories/product_variant_repository.dart`, `lib/data/repositories/product_repository.dart`, `lib/core/database/ledger.dart`, `lib/services/{inventory_service,stock_adjustment_service,product_service}.dart`, `test/stock_invariant_test.dart`.

- [x] Add a test for a movement against a non-default variant and aggregate quantity.
- [x] Ensure product create/update initializes or mirrors the default variant and ledger movement changes only the selected variant while recomputing aggregate stock.
- [x] Run focused inventory/product tests and targeted analysis.

### Task 3: Preserve variant links through sales and purchases

**Files:** `lib/data/models/models.dart`, `lib/services/{sale_service,purchase_service}.dart`, focused service tests, `docs/agent/{DEVELOPMENT_STATE,NEXT_TASK,PROJECT_CONTEXT}.md`.

- [x] Add optional variant IDs to line inputs; resolve and validate product ownership in the transaction.
- [x] Persist the resolved variant ID to line items and stock history; reverse the same variant on void.
- [x] Run the full suite (122/122), targeted analysis, web build, and `git diff --check`; update checkpoints.

Variant creation/selection UI, variant-aware barcode lookup, and displaying variant attributes in receipts/reports remain the next bounded task.
