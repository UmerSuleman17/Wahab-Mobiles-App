import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;

  Future<void> insertReceipt(String id, String transactionId, int type) =>
      database.customStatement(
        'INSERT INTO receipts '
        '(id, receipt_number, transaction_id, type, total, created_at) '
        'VALUES (?, ?, ?, ?, 10, 1794000000)',
        [id, id, transactionId, type],
      );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
  });

  tearDown(() => database.close());

  test('receipt type must reference an existing matching transaction',
      () async {
    for (var type = 0; type < 4; type++) {
      await expectLater(
        insertReceipt('orphan-$type', 'missing-$type', type),
        throwsA(anything),
      );
    }
  });

  test('receipt references prevent deleting the saved transaction', () async {
    await database.customStatement('''
      INSERT INTO sales (id, total, payment_method, payment_status, sale_type, created_at)
      VALUES ('sale-1', 10, 0, 0, 0, 1794000000)
    ''');
    await insertReceipt('receipt-1', 'sale-1', 0);

    await expectLater(
      database.customStatement("DELETE FROM sales WHERE id = 'sale-1'"),
      throwsA(anything),
    );
    expect(
      await database
          .customSelect("SELECT id FROM sales WHERE id = 'sale-1'")
          .get(),
      hasLength(1),
    );
    expect(
      await database
          .customSelect("SELECT id FROM receipts WHERE id = 'receipt-1'")
          .get(),
      hasLength(1),
    );
  });

  test('receipt cannot be changed to a different transaction type', () async {
    await database.customStatement('''
      INSERT INTO sales (id, total, payment_method, payment_status, sale_type, created_at)
      VALUES ('sale-1', 10, 0, 0, 0, 1794000000)
    ''');
    await insertReceipt('receipt-1', 'sale-1', 0);

    await expectLater(
      database.customStatement(
        "UPDATE receipts SET type = 1 WHERE id = 'receipt-1'",
      ),
      throwsA(anything),
    );
  });
}
