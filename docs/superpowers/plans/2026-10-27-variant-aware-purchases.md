# Variant-aware purchase entry

## Goal

Replace the placeholder purchase form with a provider-backed purchase workflow that submits exact product variant lines through the existing transactional PurchaseService.

## Scope and acceptance criteria

- Load real suppliers and products; show loading, empty, retryable error, and selection states.
- Add and remove multiple purchase lines. Each line stores the chosen variantId, uses the chosen variant's purchase price when the unit-price field is blank, rounds monetary inputs with the existing roundMoney helper, and rejects invalid quantity/price/line totals.
- Calculate subtotal, discount, and total with the existing money representation. Reject malformed, negative, or subtotal-exceeding discounts.
- Support paid, partially paid, and pending status using current service rules. Paid records the full total; partial requires an amount strictly between zero and total; pending records zero.
- Keep the UI cash-only in this task. The service only creates a physical-cash ledger entry for cash payments; the Mission 04 bank/card additions require separately defined accounting effects and saved-account handling.
- Submit once, retain the form when submission fails, refresh product/variant/stock-history/supplier/transaction providers on success, and return to the previous screen.
- Reuse PurchaseService for receipt creation, variant stock-in ledger writes, cash effects, and audit writes. No schema, service, dependency, money-representation, or generated-code changes.

## Out of scope

Bank/card methods and saved accounts, purchase-list/history UI, supplier payments, due dates, credit/receivable scope, scanner-origin purchase entry, and receipt/report variant labels. The existing customer/credit PRD conflict remains blocked.

## Test and verification plan

1. Add widget tests first and confirm they fail against the current placeholder screen.
2. Cover non-default variant ID and purchase-price default, multiple lines and removal, discount totals, paid/partial/pending service arguments, supplier/empty-cart validation, invalid line inputs, and submission failure with preserved form.
3. Run focused purchase widget tests and the existing purchase variant reversal test using only in-memory databases.
4. Run targeted analysis, the full Flutter test suite, formatting check, and inspect the final diff.
5. Update Mission 04 checkpoint docs with evidence and the next incomplete bounded task. Do not report Mission 04 complete.
