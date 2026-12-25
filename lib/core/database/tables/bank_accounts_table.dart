import 'package:drift/drift.dart';

/// Stores portable, masked metadata for a saved local bank-transfer account.
/// The full account identifier belongs in platform secure storage only.
class BankAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get bankName => text()();
  TextColumn get accountHolder => text()();
  TextColumn get maskedIdentifier => text()();
  TextColumn get nickname => text().nullable()();
  TextColumn get branch => text().nullable()();
  BoolColumn get requiresReentry =>
      boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
