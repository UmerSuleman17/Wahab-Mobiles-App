# Customer payment void lifecycle

## Scope

Implement reversible, per-customer-payment voiding while preserving the offline Drift/service architecture and existing REAL/double amount representation. A void marks history; it never deletes a payment or receipt.

## Acceptance criteria

1. Schema v4 adds `customer_payments.is_voided` with a false default. Migration preserves payment rows and marks payments linked to an already-voided sale as voided.
2. A new credit-sale down payment has its own customer-payment receipt and cash reference linked to the payment ID, matching later collections.
3. `CustomerPaymentService.voidPayment` is atomic and idempotent: mark the payment voided, subtract its amount from an active linked credit sale, recompute payment status, reverse linked physical cash, and append an audit event.
4. Legacy credit-sale down-payment cash entries remain reversible through the historical sale-ID reference when voiding that specific payment.
5. Voiding a sale marks all its customer payments voided and continues to reverse stock/cash exactly once. A payment receipt reads the payment’s void state; transaction history and total-received aggregation reflect it.
6. Noncash customer-payment voids do not create physical cash entries. Existing sale/customer ownership and payment validation remain enforced.
7. Test with temporary or in-memory databases only. Regenerate Drift code only after changing the annotated table. Run focused migration/financial tests, targeted analysis, then the full Flutter suite and `git diff --check`.

## Implementation sequence

- RED: add migration, individual void, linked receipt/status, history-retention, and idempotency regression tests.
- GREEN: add the schema migration and minimal service/repository/receipt integration required by those tests.
- Verify sale-void interaction and full test suite; update Mission 04 audit/checkpoint docs and this plan’s progress record.

## Design calls

- Cash reversals use `CustomerPayment.id`. For legacy down-payment rows, include the sale ID only when the payment carries the existing `Down payment for sale #` marker; regular collection cash entries already use their payment ID.
- Bank/card methods remain separate from the physical cash ledger. This slice does not add a bank ledger or saved-account workflow.
- The parent sale must still be active to void a payment individually. Voiding the sale marks all linked payments voided in the same transaction.
- The customer/credit MVP scope conflict remains tracked separately; this task only repairs the currently implemented lifecycle.
