# Product variant implementation design

Updated 2026-10-27 from PRD sections 7, 9, 10, 17-19 and `PRD_ADDENDUM_MISSION_04.md`.

## Product model

- `Product` remains the catalog parent; each stock identity is a `ProductVariant` with its own identifiers, prices, minimum stock, and quantity.
- `Products.quantity` is the aggregate of its variant quantities. All stock changes go through the existing transactional `Ledger.moveStock` path; never edit either quantity directly from presentation code.
- Legacy products and stock history are linked to a default variant by schema v3. A variant with stock or history cannot be removed.
- General Product variants use SKU/barcode as their distinguishing identity. Mobile Phone variants may use RAM, storage, and color. Do not collect IMEI/serial data without a separate privacy decision.

## Stock form loop

- Stock In, Stock Out, and Stock Adjustment each select a catalog product and an explicit variant. A product passed from navigation is preselected; otherwise the selector loads real products. The default variant is initially selected, and the user can choose another variant.
- The selector shows the variant’s identity and available quantity. Stock Out validates against that variant’s available quantity and the ledger remains the final authority on insufficient stock.
- Stock In stores the entered unit purchase price; if omitted, it uses the selected variant’s purchase price. It records an inventory movement only; supplier bills, payment, and receipts belong to the separate Purchase workflow.
- Stock Adjustment requires a reason and uses `StockAdjustmentService`, preserving its atomic ledger and audit writes. The service remains authoritative for the configured negative-stock policy.
- Product Details history identifies the variant for each movement. A null legacy link is labeled “Variant not recorded”; an unresolved non-null link is shown as unavailable rather than guessed.
- Successful writes refresh product aggregates, variant quantities, product history, and transaction history. Failed writes leave quantities/history unchanged and keep the form available with an error.

## Boundaries and follow-on loops

This slice does not add schema changes, new dependencies, cloud behavior, or financial side effects. Variant selection for purchases/sales, scanner lookup, returns, receipts, and reports remains separate work. Stock In/Out remain quick inventory movements; they are not presented as purchases or sales.
