import 'package:drift/drift.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';

class BankAccountRepository {
  BankAccountRepository(this._db);

  final AppDatabase _db;

  Future<List<BankAccount>> getAll() => (_db.select(_db.bankAccounts)
        ..orderBy([
          (account) => OrderingTerm.asc(account.bankName),
          (account) => OrderingTerm.asc(account.accountHolder),
        ]))
      .get();

  Future<BankAccount> getById(String id) async {
    final account = await (_db.select(_db.bankAccounts)
          ..where((row) => row.id.equals(id)))
        .getSingleOrNull();
    if (account == null) {
      throw RecordNotFoundException('Bank account', id);
    }
    return account;
  }

  Future<void> create(BankAccountsCompanion account) async {
    await _db.into(_db.bankAccounts).insert(account);
  }

  Future<void> updateMetadata(
    String id,
    BankAccountsCompanion account,
  ) async {
    final changed = await (_db.update(_db.bankAccounts)
          ..where((row) => row.id.equals(id)))
        .write(account);
    if (changed == 0) throw RecordNotFoundException('Bank account', id);
  }

  Future<void> setRequiresReentry(String id, bool required) async {
    final changed = await (_db.update(_db.bankAccounts)
          ..where((row) => row.id.equals(id)))
        .write(BankAccountsCompanion(
      requiresReentry: Value(required),
      updatedAt: Value(DateTime.now()),
    ));
    if (changed == 0) throw RecordNotFoundException('Bank account', id);
  }

  Future<void> delete(String id) async {
    final changed = await (_db.delete(_db.bankAccounts)
          ..where((row) => row.id.equals(id)))
        .go();
    if (changed == 0) throw RecordNotFoundException('Bank account', id);
  }

  Future<bool> hasFinancialReferences(String id) async {
    final result = await _db.customSelect(
      '''
      SELECT EXISTS (
        SELECT 1 FROM sales WHERE bank_account_id = ?
        UNION ALL SELECT 1 FROM purchases WHERE bank_account_id = ?
        UNION ALL SELECT 1 FROM customer_payments WHERE bank_account_id = ?
        UNION ALL SELECT 1 FROM supplier_payments WHERE bank_account_id = ?
        UNION ALL SELECT 1 FROM expenses WHERE bank_account_id = ?
      ) AS in_use
      ''',
      variables: List.filled(5, Variable.withString(id)),
    ).getSingle();
    return result.read<int>('in_use') != 0;
  }
}
