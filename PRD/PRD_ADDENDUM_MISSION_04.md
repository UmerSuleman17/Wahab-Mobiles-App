# WM_APP PRD Addendum — Mission 04 Approved Requirements

**Status:** Approved additions; implementation and product decisions are tracked separately.  
**Baseline:** `PRD_APP.txt` remains the original 58-section product requirements document. This addendum does not rewrite or silently attribute these requirements to the original PRD.

## 1. Mobile phone product attributes

Support both Mobile Phone and General Product types. Mobile-specific fields apply only to phones and remain optional where they do not apply to unrelated products. Phone data may include brand/company, model, RAM, internal storage/ROM, color, and a model or variant identifier. Optional serial/IMEI data requires a separate necessity and privacy decision. Basic product information, supplier, image, notes, purchase and selling prices, quantity, minimum stock, SKU, and barcode must follow the existing product and service boundaries.

## 2. Product variants and inventory

A phone model can have multiple separately tracked configurations, including RAM, storage, color, prices, quantity, and optional SKU/barcode. A variant is an inventory identity: purchases, sales, returns/reversals, stock adjustments, scanning, history, receipts, and reports must identify the exact variant. Parent product totals must aggregate variant quantities once, without double counting.

Use a normalized model and a data-preserving migration. Existing products, stock, prices, identifiers, and history must remain interpretable. Do not change stock outside the atomic ledger-backed business services. Migration and variant operations require temporary-database tests.

## 3. Payment methods and saved bank accounts

Use consistent payment-method names across applicable sales, purchases, customer collections, supplier payments, expenses, and cash/bank workflows:

- Cash
- Credit Card
- Funds Transfer / Bank Transfer

Credit sale remains a debt/payment-status concept and is not a credit-card method. Noncash receipts must not inflate the physical cash drawer. The user decided that a Bank Transfer records the selected bank account for attribution only and does not update bank balances in this MVP. Do not store card credentials or online banking secrets.

Allow reusable saved bank accounts for transfers, with validated bank name, account holder, account number or IBAN, optional nickname/branch/description, searchable selection, and masked display. The user chose device-local secure storage for full identifiers and masked metadata in backups; restore requires re-entry. Schema v6 adds nullable foreign-key account references on sale, purchase, payment, and expense rows; the existing functional payment forms validate and persist the selection, and referenced accounts remain protected by history. The chosen account does not change bank balances or physical cash. Card settlement and clearing remain future work. The Credit Sale screen remains a placeholder under the bounded-scope decision, though its service supports bank-attributed down payments. Historical payment-method indexes stay stable.

## 4. Expense purpose

Improve expense-purpose capture and review so an expense can be recorded with a clear business purpose and relevant supporting description, while preserving atomic expense/cash or noncash accounting and audit history. Final categories and any accounting treatment that affects reports require source/PRD reconciliation before schema changes.

## 5. Decisions and compatibility constraints

- Do not change the SQLite REAL / Dart double money representation until supported currency precision and migration requirements are documented.
- Keep existing Drift transaction, repository, service, provider, and presentation boundaries.
- Preserve old transaction interpretation when adding payment methods or variant references.
- Decide how existing products map to default variants and how historical ledger rows remain linked before creating a migration.
- Avoid collecting IMEI/serial numbers unless the business establishes a need and retention policy.
- The original PRD's §23 versus §§51–58 customer/credit scope conflict remains unresolved and must stay blocked.
