# Receipt list wiring plan

## Scope

Replace the receipt list's sample rows with locally saved receipts and connect rows to the existing receipt detail route. Keep receipt creation, numbering, financial writes, schema, and backup format unchanged.

## Acceptance criteria

- The list reads all saved receipts ordered newest first through the existing `ReceiptRepository`.
- It searches receipt numbers case-insensitively and shows a distinct no-match state.
- Each row shows the saved receipt number, date, type, and amount, and opens `/receipts/<saved-id>`.
- Empty, loading, and error states are truthful; the error state can retry.
- Focused widget tests use an in-memory database and cover repository updates, search, empty/error/retry, and saved-ID navigation.

## Implementation steps

1. Add a repository watch query and Riverpod stream provider for ordered receipts.
2. Replace hard-coded list content and the inert filter control with saved rows, search, and explicit states.
3. Add focused receipt-list tests before implementation and confirm they fail against the current screen.
4. Run receipt list/detail tests, targeted analysis, formatter check, `git diff --check`, then rebuild and check the existing web preview.
5. Update the audit and continuation checkpoint with observed results and the next bounded task.

## Files

- `lib/data/repositories/receipt_repository.dart`
- `lib/features/receipts/providers/receipt_providers.dart`
- `lib/features/receipts/presentation/receipt_list_screen.dart`
- `test/receipt_list_screen_test.dart`
- `docs/agent/COMPLETION_AUDIT.md`
- `docs/agent/DEVELOPMENT_STATE.md`
- `docs/agent/NEXT_TASK.md`
- `docs/agent/REPAIR_PROGRESS.md`
