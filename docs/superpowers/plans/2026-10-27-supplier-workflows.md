# Supplier Workflows Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the supplier demo screens with persisted supplier create, edit, search, safe-delete, balance, and purchase-history workflows.

**Architecture:** Keep supplier CRUD and audit orchestration in a service, SQL and history-preserving deletion in `SupplierRepository`, and asynchronous screen state in Riverpod providers. Reuse the existing supplier account aggregate and purchase query; do not change financial transaction semantics or schema.

**Tech Stack:** Flutter 3.24.5, Dart 3.5.4, Riverpod, Drift/SQLite, existing supplier/purchase repositories and ledger.

**Spec:** `PRD/PRD_APP.txt` supplier/purchase requirements; `docs/agent/COMPLETION_AUDIT.md` A-03/A-08; `AGENTS.md` product, transaction, and data-integrity constraints.

## Global Constraints

- Preserve the offline-first, single-business Flutter/Riverpod/Drift architecture.
- Keep SQL in repositories, business validation/audit in services, and async UI state in providers.
- Do not physically delete supplier purchase or payment history; keep repository protection and unlink products only when a history-free supplier is deleted.
- Add no dependencies and make no database/schema or financial calculation changes.
- Use only in-memory or temporary databases in tests; do not touch real business data.

## Review Focus

- Empty/whitespace supplier names must be rejected by both UI and service; failed writes leave no audit entry.
- Supplier detail totals must exclude voided purchases while history may still display them as voided.
- A supplier with a purchase or payment history must remain undeletable; related financial rows remain untouched.
- Search must handle case and surrounding whitespace, across name, phone, and email.
- Missing supplier IDs and database errors must produce recoverable UI states, not fake supplier details.

### Task 1: Supplier service and safe audited CRUD

**Files:**
- Create: `lib/services/supplier_service.dart`
- Modify: `lib/data/repositories/supplier_repository.dart`
- Test: `test/supplier_service_test.dart`

**Interfaces:**
- Produce `SupplierService(AppDatabase, {SupplierRepository? suppliers})` with `create`, `update`, and `delete` methods using the repository's existing field names.
- Add a repository `deleteInTransaction(String id)` operation; keep `delete(String id)` as a self-transactional wrapper for any existing repository callers.

- [x] Write tests for trimmed create/update values and matching supplier audit entries, blank-name rejection without writes, history-protected deletion, and successful history-free deletion with audit.
- [x] Run `flutter test --no-pub test/supplier_service_test.dart` and confirm the expected failure was the missing service/API.
- [x] Implement the minimal service/repository changes. Create, update, and delete plus their audit entry commit in the same Drift transaction.
- [x] Rerun the focused service tests; all 7 pass, including audit-failure rollback.

### Task 2: Supplier providers and functional screens

**Files:**
- Create: `lib/features/suppliers/providers/supplier_providers.dart`
- Modify: `lib/features/suppliers/presentation/supplier_list_screen.dart`
- Modify: `lib/features/suppliers/presentation/add_edit_supplier_screen.dart`
- Modify: `lib/features/suppliers/presentation/supplier_detail_screen.dart`
- Modify: `lib/features/purchases/presentation/create_purchase_screen.dart`
- Modify: `lib/features/supplier_payments/presentation/supplier_payment_screen.dart`
- Test: `test/supplier_management_screen_test.dart`

**Interfaces:**
- Provide a live `supplierAccountsProvider`, `supplierRecordProvider(String id)`, and `supplierOverviewProvider(String id)` containing `SupplierAccount` and supplier purchase history.
- Provide `supplierServiceProvider` backed by the existing database and repository providers.

- [x] Add widget tests for live/searchable supplier rows, create/edit persistence, supplier detail totals/history, recoverable missing/error states, and delete confirmation/history rejection.
- [x] Run the first supplier widget test and observe it fail because the current screen displays hard-coded supplier rows.
- [x] Implement list search over name/phone/email; create/edit forms that save through the service; detail cards and purchase history from providers; explicit confirmation before history-free deletion; and the correct `/suppliers/:id/edit` route.
- [x] Invalidate supplier detail/account providers after supplier edits, purchases, and supplier payments so balances refresh when navigating back.
- [x] Rerun supplier widget tests (5/5) and purchase/supplier-payment regressions.

### Task 3: Mission checkpoint and verification

**Files:**
- Modify: `docs/agent/COMPLETION_AUDIT.md`
- Modify: `docs/agent/DEVELOPMENT_STATE.md`
- Modify: `docs/agent/NEXT_TASK.md`

- [x] Update supplier PRD rows and the completed-loop checkpoint with focused test/analyzer results; preserve all older dirty work.
- [x] Run combined focused supplier, purchase, and supplier-payment suites (30/30); changed-file analysis reports no issues.
- [x] `git diff --check` exits 0; `flutter build web --no-pub` passes in 241.1s; the existing preview returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`.
- [x] Do not claim the full mission or platform release acceptance is complete from this bounded slice.

## Execution ledger

- Initial service-test run failed to compile because `SupplierService` did not exist (expected red); the service and repository boundary were then added.
- Initial screen test found the literal `Supplier Name 0` row (expected red). Drift's query-stream close timer required explicitly disposing the provider scope, advancing the test clock, and awaiting database close in widget-test cleanup.
- Final focused run: **30/30** across supplier service, supplier screens, purchase variant form, and supplier payment screen. `dart analyze` on all changed Dart files: **No issues found**. `git diff --check` exits 0.
- `flutter build web --no-pub` succeeds in **241.1s**; the existing preview returns HTTP 200 for `/`, `/main.dart.js`, and `/sqlite3.wasm`.
- Independent read-only review found no actionable supplier-loop issue. No code generation, schema change, dependency change, Git staging, or commit was made.
