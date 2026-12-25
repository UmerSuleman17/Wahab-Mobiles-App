# Bank Transfer Account Selection and Transaction References

Status: complete for the existing functional sale, purchase, customer-payment, supplier-payment, and expense workflows. The existing Credit Sale screen remains a placeholder under the user-approved bounded scope; the service supports a bank-attributed down payment when that screen is wired in a later task.

## Goal

Let users choose a saved business bank account in each existing Bank Transfer payment workflow and retain that choice on the corresponding payment row. This slice records account attribution only. It does not change bank balances or physical cash.

## Product constraints

- Preserve the user's saved-account decision: full identifiers stay in `flutter_secure_storage`; Drift and backups contain masked metadata; restores require re-entry.
- Keep `Cash`, `Bank Transfer`, `Other`, and `Credit Card` enum values and labels stable.
- Only `Bank Transfer` payment rows may reference a bank account. Require a saved account whose identifier has been re-entered when a positive payment is recorded.
- Keep existing cash-ledger behavior exactly as-is. Do not create bank or card balance movements while settlement timing is undecided.
- Preserve old native and portable backups through schema migrations; normalize missing optional account references to null.
- Never delete an account that is referenced by payment history. Do not collect online banking credentials or card numbers/CVVs.

## Acceptance criteria

1. Schema v6 adds nullable, foreign-key-protected `bank_account_id` references to sale, purchase, customer-payment, supplier-payment, and expense rows. Existing rows migrate with null references.
2. Portable schema-v4 and schema-v5 backups remain importable. Missing account tables/references normalize to empty/null; restore still forces account re-entry and validates foreign keys before commit.
3. A searchable, masked account picker appears only for Bank Transfer. It does not allow choosing accounts requiring re-entry, offers a path to add/re-enter accounts without losing the in-progress form, and preserves other form state.
4. Sale, credit-sale down-payment, purchase, customer payment, supplier payment, and expense service paths validate account ownership/readiness and persist account references in their existing atomic transaction. Other methods cannot carry a bank-account reference. The Credit Sale screen itself remains unwired.
5. Cash ledger totals and all existing cash behavior remain unchanged. Card payments remain outside cash and bank balances.
6. Focused service/migration/backup/widget tests use only fake secure storage and in-memory/temporary databases. Targeted analysis and the full Flutter suite pass.

## Implementation tasks (TDD)

### 1. Schema v6 and backup compatibility

- Add nullable `bankAccountId` foreign keys with `ON DELETE RESTRICT` to the five payment-bearing tables.
- Raise the schema to v6 with additive v5 migration and regenerate Drift output.
- Extend portable backup normalization for v4 (no account table or references) and v5 (account table, no payment references); fill absent references with null.
- Extend staged native restore migration to accept v4 and v5 candidates.
- Add v4/v5 migration and backup round-trip regressions, including reference preservation and account-removal protection.

### 2. Reusable searchable picker

- Add a shared search sheet that matches bank, account holder, nickname, branch, and masked identifier.
- Display only masked identifiers and disable accounts marked `requiresReentry`; offer “Add or re-enter” by opening Settings and refreshing on return.
- Hide and clear the selection when the payment method changes away from Bank Transfer.
- Cover search, selection, re-entry gating, empty/error states, and form-state preservation.

### 3. Service and form integration

- Add a shared payment-boundary validator for method, positive paid amount, account existence, and `requiresReentry` state.
- Pass `bankAccountId` from Sale, Credit Sale down payment, Purchase, Customer Payment, Supplier Payment, and Expense forms into their existing services.
- Store the reference on the actual payment row; for a credit-sale down payment, use its linked customer-payment row as the payment source of truth.
- Block removing any saved account referenced by sales, purchases, payments, or expenses.
- Add service tests proving bank references persist atomically, non-bank methods reject them, void/reversal history retains references, and bank/card methods never create physical-cash rows.

## Verification

- Run focused v4/v5/v6 migration tests, service validation tests, account-picker/payment-form tests, portable backup tests, and native restore tests.
- Run targeted analysis of changed sources/tests, the full Flutter suite, and `git diff --check`.
- Do not stage, commit, initialize Git, or discard unrelated workspace changes.

## Follow-up

The user decided account attribution only and no bank balance change in this MVP. Card clearing, opening-bank balance, and reconciliation reports remain out of scope. Keep the PRD §23/§§51–58 credit-scope conflict blocked.

## Outcome (2026-10-27)

- Added schema v6 account references, portable schema-v4/v5 compatibility, staged native migration, and removal protection.
- Added a searchable masked picker to the existing active payment forms and validated/persisted references atomically in the relevant service rows.
- Focused suites passed **75/75**; full Flutter suite passed **251/251**; changed-file analysis reported **No issues found**; `git diff --check` was clean.
- Next: rebuild and smoke-test the web preview after the v6 changes.
