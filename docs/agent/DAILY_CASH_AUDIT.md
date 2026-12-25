# Daily business cash audit

| Feature | Status | Evidence |
|---|---|---|
| Opening cash | PARTIALLY IMPLEMENTED | `CashService` sums prior ledger entries. Physical closing differences do not automatically carry forward. |
| Daily cash | AVAILABLE & WORKING | Signed category totals and incoming/outgoing are shown in `daily_cash_screen.dart`. Cash includes opening in total incoming. |
| Sales | AVAILABLE & WORKING | `SaleService` posts cash sales and reversals. Sales history and reports use saved dates. |
| Incoming stock | PARTIALLY IMPLEMENTED | `PurchaseService` stores supplier, items, time and payment status. Only the paid cash portion posts to cash. Separate supplier payments post separately. Source beyond supplier and notes is unstructured. |
| Expenses | PARTIALLY IMPLEMENTED | `ExpenseService` stores category, amount, purpose, method and timestamp. The form lacks separate payee, editable date and notes. |
| Other cash | PARTIALLY IMPLEMENTED | `CashService.addCashEntry` exists. Dedicated entry forms and audit coverage remain open. |
| Closing | PARTIALLY IMPLEMENTED | `CashService.closeDay` stores expected, actual and difference with audit. Reclosing updates the row. Closed dates remain writable and a separate correction process is missing. |
| Dashboard | PARTIALLY IMPLEMENTED | The dashboard shows sales, expenses, expected cash, opening cash, cash received and paid, and saved physical count and difference. |
| Reports | PARTIALLY IMPLEMENTED | `ReportService` supports dated sales, purchases, expenses and cash flow. Closing history and report PDF/Excel export remain open. |
| PKR | PARTIALLY IMPLEMENTED | PKR defaults and two decimal rounding exist. Setup permits other currency labels. |

## Financial rules

Cash totals use signed ledger entries. Credit, bank and card turnover stay outside physical cash. Purchase totals and supplier payments must never both be counted as cash outflow for the same payment. Voids retain history and post signed reversals.

Opening cash follows the cumulative ledger. Applying physical differences to subsequent days requires an explicit correction policy. Closed days currently allow later writes.

## Prioritized implementation

1. Signed daily totals and dashboard cash metrics are implemented. Focused cash and financial tests passed 56/56 and dashboard and layout tests passed 20/20.
2. Define and implement controlled closing corrections and closed-day write protection.
3. Improve daily sales filters and refresh coverage.
4. Surface stock source and payment details in purchase history.
5. Add expense payee, notes and date with a compatible migration.
6. Add standalone cash entry forms with atomic audit records.
7. Add closing history and report export.

The full Flutter suite passed 389/389. The web build passed in 271.9 seconds. Targeted cash analysis reported no issues. Tests use isolated databases. Dashboard cash metrics passed existing dashboard and layout tests.

The implementation retains ledger-based opening cash. Closing corrections, closed-day protection, expense details, standalone cash entry and report export remain open.
