# Variant-Aware Cash Sale Workflow Plan

> **For agentic workers:** Execute this bounded plan inline. The workspace contains prior uncommitted Mission 04 changes; preserve them.

**Goal:** Replace the placeholder cash-sale screen with a working multi-line form that submits each selected product variant through `SaleService.createCashSale`.

**Architecture:** Keep the existing `SaleService`, `LineItemInput`, Riverpod product/variant providers, and transactional ledger. Add a reusable line-item editor for product/variant selection, quantity, and selling price. Keep credit sale and receivables behavior out of this slice while the documented PRD scope conflict remains unresolved.

**Tech:** Flutter 3.24.5, Dart 3.5.4, Riverpod, Drift/SQLite, `flutter_test`.

## Constraints and acceptance

- Each cash-sale line sends the exact selected `variantId`, positive finite quantity, and selling price; blank price defaults to that variant's selling price.
- Multiple lines can be added and removed; displayed subtotal and total use the existing rounding helper, and a discount cannot be negative, non-finite, or exceed subtotal.
- Submit calls `SaleService.createCashSale` once, disables repeat taps, shows errors without clearing the cart, and refreshes affected product/variant/history providers after success.
- Preserve the existing cash-only method for this slice; do not add bank/other methods before their accounting workflow is verified.
- Negative stock remains governed by the existing service setting. The UI does not bypass service validation or change ledger rules.
- Do not wire credit sale/receivables, reminders, scanner-origin Add-to-Sale, purchases, or receipts in this loop. Credit scope remains blocked by PRD §23 versus §§51–58.
- No schema, code generation, dependency, money representation, or business database changes.

## Implementation and verification

1. Add failing widget tests using recorded `SaleService` calls and in-memory fixture records: non-default variant ID, selling-price default, totals/discount, invalid quantity/discount, empty cart, and service error retention.
2. Implement a small line-item editor that selects product/variant, validates quantity/price, adds/removes lines, and reports `LineItemInput` values to the screen.
3. Replace `CreateSaleScreen` placeholder rows with the editor, computed totals, discount/notes, and one guarded `createCashSale` submit path.
4. Keep the existing service-level test that creates and voids a sale with a non-default variant; run it with the focused UI tests.
5. Run the full Flutter suite, targeted analysis, format check, and diff review. Update Mission 04 audit/checkpoint docs and record the next bounded task.

## Workspace ruling

Stay in the current dirty checkout because creating a worktree would exclude uncommitted Mission 04 source. Avoid staging, committing, stashing, reverting, or broad reformatting; inspect only this loop's changes.
