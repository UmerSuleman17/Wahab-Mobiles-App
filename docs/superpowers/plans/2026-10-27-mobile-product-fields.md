# Mobile Product Fields and Additive Migration

> Keep this as one bounded product-data loop. Do not alter financial representation or introduce variant stock in this task.

**Goal:** Let the existing product identity be classified as General Product or Mobile Phone, and capture optional phone brand/model/RAM/storage/color while retaining the current ledger-backed product quantity model.

**Variant architecture decision:** `Products` remains the catalog parent. A later normalized `ProductVariants` table will be the inventory identity and hold RAM, storage, color, SKU/barcode, variant prices, minimum stock, and variant quantity. Every existing product will migrate to one deterministic default variant without changing its product ID. Existing sale items, purchase items, and stock ledger rows retain their `product_id` and gain a variant reference backfilled to that product's default variant. Receipt rows remain linked through their transaction, so receipt IDs and transaction IDs do not change. Parent product quantity will remain a transactionally maintained aggregate for compatibility; variant queries must not sum both parent and variant rows. New/legacy service calls will resolve a selected variant or the default variant, and stock, sale, purchase, return, scanner and report writes must carry that variant ID.

The current loop only adds product type and optional phone specifications using an additive v1-to-v2 migration. It does not create the variants table or expose multiple stock identities. The future variant migration must be implemented separately with temporary-database tests for data preservation, rollback, foreign-key integrity, one-default-variant mapping, and no aggregate double counting. IMEI/serial capture remains deferred pending a privacy and retention decision.

**Acceptance criteria:**

- Existing v1 rows upgrade as `general` and preserve IDs, names, identifiers, prices, quantity, minimum stock, category/supplier references, notes, and timestamps.
- New and edited products persist a supported product type and optional phone-only specifications through the existing service/repository boundaries.
- Switching to General Product hides phone fields and saves them as null; editing an existing mobile record restores its saved values.
- No schema change in this loop alters sale, purchase, receipt, cash, or stock-ledger records.
- Tests use only a hand-built v1 fixture and in-memory/temporary databases.

## Tasks

1. [x] Add failing migration and Add/Edit widget tests for the v1 default and mobile specifications.
2. [x] Add product type/specification columns and a tested additive migration.
3. [x] Add model validation and conditional mobile fields to Add/Edit Product.
4. [x] Show saved phone specifications in Product Details.
5. [x] Product/migration tests passed 13/13; integration suites passed 31/31; full suite passed 119/119; targeted analysis passed; web build passed and serves HTTP 200.

**Migration evidence:** A temporary v1 SQLite file is upgraded and retains its product ID, name, SKU/barcode, category/supplier IDs, prices, quantity, minimum stock, image path, notes and timestamps. New type defaults to `general`; phone fields are null. The migration leaves sales, purchases, receipts, cash and ledger tables untouched.

**Backup evidence:** Portable backup tests confirm product type, brand, model, RAM, storage and color survive export and restore.

**Deferred variant work:** This task stores one product configuration on the product row. It does not create multiple inventory identities. Before adding variant schema, test one default variant per legacy product plus every old transaction/ledger link and aggregate calculations.
