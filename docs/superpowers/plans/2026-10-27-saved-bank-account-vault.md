# Saved Bank Transfer Accounts and Restore Safety

## Goal

Add local reusable bank-account records without placing full account numbers in SQLite or portable backups. Keep the full identifier in platform secure storage, persist only masked metadata, and require the identifier to be entered again after restoring either backup format. This bounded loop establishes safe account management; payment-form selection and bank-ledger postings remain a subsequent financial workflow loop.

## Product constraints

- No cloud sync or shared database. Web accounts and secrets remain per browser profile.
- Account metadata in `.wmbak` contains a masked identifier only. Full identifiers are re-entered after restore.
- Use the already-installed `flutter_secure_storage` package, after verifying its supported API and web limitations. Do not store online banking passwords, PINs, OTPs, card numbers, or CVV.
- Preserve all existing rows, financial history, payment enum indexes, cash semantics, and REAL/double money representation.
- Support migration from schema v4 and existing v4 portable backups; native staged restores must migrate before replacing the active file.
- Account rows referenced by later financial history must not be physically deleted; this loop may expose deletion only for unused accounts.

## Acceptance criteria

1. Schema v5 adds a bank-account metadata table with no full account-number column; v4 upgrades preserve all prior rows.
2. Account creation/update stores the full identifier only in an injectable secure-vault abstraction. SQLite and exported backup bytes contain only a masked value. Failed vault writes leave a recoverable account marked as needing re-entry.
3. Settings exposes saved-account add, edit, list, and safe removal for unused accounts. Account identifiers are masked in all list/detail UI; restored accounts visibly request re-entry.
4. Portable export includes masked account metadata only. Import validates first, replaces rows atomically, and marks every restored account as needing re-entry. Existing schema-v4 `.wmbak` files remain importable with an empty account table.
5. Native restore migrates a staged v4 database, validates the current schema, and marks restored accounts as needing re-entry before reporting success; failed restore retains the previous database.
6. Focused tests use fake secure storage and in-memory/temporary databases only. Targeted analysis and the full Flutter suite pass; no business database is used.

## Implementation tasks (TDD)

### 1. Schema and restore compatibility

- Add `BankAccounts` with bank name, holder, masked identifier, optional nickname/branch, `requiresReentry`, and timestamps. Do not add a raw identifier column.
- Register the table, raise `schemaVersion` to 5, and create it additively for v4 databases.
- Add a v4-to-v5 migration test that preserves existing customer, sale, ledger, receipt, and audit rows.
- Update portable backup inspection to accept the previous schema-v4 shape and normalize it to the current table set; reject unknown tables/columns.
- Add tests for v4 portable normalization and v5 round-trip metadata.

### 2. Local secure vault and account service

- Define an injectable vault API and production adapter around `FlutterSecureStorage`; isolate account-number keys by account ID and delete only owned keys.
- Add a service/repository path for create, update/re-enter, list, and removal. Normalize and validate identifiers; derive a last-four mask; never return the full identifier from ordinary list APIs.
- Use a `requiresReentry` state transition so a vault failure cannot expose or silently trust stale data. Disallow removal when financial history references an account once such references exist.
- Test masking, no plaintext database values, create/update failure recovery, and removal behavior with a fake vault.

### 3. Settings management UI

- Add a Bank Accounts route from Settings with a saved-account list, masked identifiers, re-entry status, add/edit form, and confirmation before removal.
- Keep account-number text transient in the form and clear it after successful save. Do not provide reveal/copy controls.
- Cover empty/loading/error/retry states, form validation, masking, and removal confirmation with widget tests.

### 4. Backup lifecycle safety

- Portable restore overrides `requiresReentry` to true for every imported account inside the restore transaction. No secure-vault content enters the backup.
- Native restore upgrades only the staged candidate, validates it against the current schema, and marks restored account rows as requiring re-entry through the reopened database lifecycle before success.
- Add temporary-file tests for v4 native upgrade, portable v4 compatibility, forced re-entry, and rollback behavior. Preserve old backups and never touch real business data.

## Verification

- Run focused migration, bank-account service/UI, portable backup, and native backup tests.
- Run targeted analysis for changed Dart sources/tests and the full Flutter suite.
- Run `git diff --check`; do not stage, commit, initialize Git, or discard unrelated workspace changes.
- Update `docs/agent/DEVELOPMENT_STATE.md`, `NEXT_TASK.md`, `DECISIONS.md`, and `REPAIR_PROGRESS.md` with exact results and the next bounded task.

## Scope after this loop

Payment forms still need account selection and transactional bank-ledger entries for bank transfers; card clearing/settlement remains separate and must not be represented as physical cash or a bank deposit. Reports, payment void/reversal semantics, and full release acceptance remain part of the larger Mission 04 audit.
