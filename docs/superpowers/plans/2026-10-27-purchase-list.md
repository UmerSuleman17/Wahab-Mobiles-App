# Purchase history list wiring plan

## Scope

Replace the purchase list's sample rows with saved purchases and supplier names, while keeping the create-purchase route and all purchase business logic unchanged.

## Acceptance criteria

- The list watches purchases joined to their saved suppliers and sorts newest first.
- Rows show supplier, date, total, and payment status; voided history remains visible as voided.
- Search matches supplier names and purchase notes without case sensitivity.
- Each row opens the existing transaction detail route using the saved purchase ID.
- Loading, empty, no-match, and error/retry states are truthful, and the create action remains available.
- Widget tests use an in-memory database and verify live updates, search, status, navigation, empty/error/retry, and create-route preservation.
- No purchase service, receipt generation, accounting, schema, or dependency changes.

## Implementation steps

1. Add the failing widget tests using temporary Drift data and a test GoRouter.
2. Add a repository stream that joins purchases to suppliers, plus a Riverpod provider.
3. Replace the hard-coded list with saved rows and explicit screen states.
4. Run the purchase list and purchase form regression suites, targeted analysis, formatter, `git diff --check`, and a web build/localhost smoke check.
5. Update the audit, development state, next task, and repair progress from verified results.

## Files

- `lib/data/models/models.dart`
- `lib/data/repositories/purchase_repository.dart`
- `lib/features/purchases/providers/purchase_providers.dart`
- `lib/features/purchases/presentation/purchase_list_screen.dart`
- `test/purchase_list_screen_test.dart`
- `docs/agent/COMPLETION_AUDIT.md`
- `docs/agent/DEVELOPMENT_STATE.md`
- `docs/agent/NEXT_TASK.md`
- `docs/agent/PROJECT_CONTEXT.md`
- `docs/agent/REPAIR_PROGRESS.md`
