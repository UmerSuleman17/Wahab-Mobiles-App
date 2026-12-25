# Customer directory and detail screens

## Scope

Replace the hardcoded Customer List and Customer Details preview rows with saved account, credit-sale, and payment data. Add the missing customer add/edit form through a validating `CustomerService` that audits each write in the same Drift transaction. Keep business calculations in repositories/services and screen state in Riverpod. Put a user-initiated WhatsApp draft action on each open credit sale; it must include sale total, amount received, remaining amount, due date, and saved business contact, and must never mark a reminder as sent or send automatically.

## Acceptance criteria

- Customer List shows saved names, phone numbers, and outstanding balances; search filters saved customers by name or phone; selecting a row opens its actual customer ID.
- Customers can be added and edited with a required name and phone; each write is validated and audited atomically.
- Loading, retryable failure, empty-list, and no-match states are explicit.
- Customer Details shows saved customer identity/contact, current outstanding balance and overdue amount, saved credit-sale history, and all saved payment history including voided rows.
- Recording a payment uses the existing route/service and refreshes the detail when returning.
- Each open credit-sale row can open a user-controlled WhatsApp draft with saved customer/business details, sale total, received amount, remaining amount, and due date. Missing phone and launch failure are handled truthfully.
- No automatic scheduler/API delivery, database schema change, financial mutation, or new dependency.

## Files to touch

- `lib/services/customer_service.dart` and its provider (validated atomic CRUD).
- `lib/features/customers/providers/customer_providers.dart` (new Riverpod read providers).
- `lib/features/customers/presentation/customer_list_screen.dart`, `customer_detail_screen.dart`, and new `add_edit_customer_screen.dart`.
- Focused in-memory service/widget tests for validation/auditing, saved list/detail state, search, real-ID navigation, retained voided history, payment-return refresh, and WhatsApp draft content.
- `docs/agent/DEVELOPMENT_STATE.md`, `NEXT_TASK.md`, `COMPLETION_AUDIT.md`, and `REPAIR_PROGRESS.md` after verification.

## Verification

Run the new customer screen tests, relevant existing customer-payment and financial suites, targeted analysis, formatting, and a web build. Do not use business data. Full-suite shards remain a separate verification item.
