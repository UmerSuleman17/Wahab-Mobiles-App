# Customer collection receipt creation

## Goal

Create a customer-payment receipt for each accepted credit-sale collection, linked to its payment record and committed atomically with the existing payment, sale-balance, cash-ledger, and audit writes.

## Acceptance criteria

- Accepted collection creates exactly one ReceiptType.customerPayment receipt.
- Receipt transactionId points to the new customerPayments row ID; receipt total uses the normalized payment amount.
- ReceiptService can resolve the saved customer/payment details and method.
- Existing invalid, overpayment, ownership, and transaction behavior remains intact.

## Out of scope

Customer-payment void state/lifecycle, bank/card ledger effects, receipt PDF/share UI, and the unresolved §23 versus §§51–58 scope decision.

## Verification

Add a temporary-database regression to the existing customer collection service test first; confirm it fails because no receipt exists. Add the receipt inside the existing transaction, then run focused financial tests, targeted analysis, full Flutter suite, and diff review.
