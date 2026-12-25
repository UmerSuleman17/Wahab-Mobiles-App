import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:wm_app/core/database/app_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late Directory directory;
  late AppDatabase database;

  setUp(() async {
    directory =
        await Directory.systemTemp.createTemp('wm-customer-payment-v3-');
  });

  tearDown(() async {
    await database.close();
    await directory.delete(recursive: true);
  });

  test('v3 upgrade preserves payments and marks payments of voided sales',
      () async {
    final file = File('${directory.path}/legacy.db');
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute('CREATE TABLE customers (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('CREATE TABLE purchases (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute(
        'CREATE TABLE supplier_payments (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('CREATE TABLE expenses (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('''
      CREATE TABLE sales (
        id TEXT NOT NULL PRIMARY KEY,
        is_voided INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute('''
      CREATE TABLE customer_payments (
        id TEXT NOT NULL PRIMARY KEY,
        customer_id TEXT NOT NULL REFERENCES customers(id),
        sale_id TEXT REFERENCES sales(id),
        amount REAL NOT NULL,
        payment_method INTEGER NOT NULL,
        reference TEXT,
        notes TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
    raw.execute("INSERT INTO customers (id) VALUES ('customer-1')");
    raw.execute("INSERT INTO sales (id, is_voided) VALUES ('active-sale', 0)");
    raw.execute("INSERT INTO sales (id, is_voided) VALUES ('voided-sale', 1)");
    raw.execute('''
      INSERT INTO customer_payments (
        id, customer_id, sale_id, amount, payment_method, created_at
      ) VALUES
        ('active-payment', 'customer-1', 'active-sale', 4.25, 0, 1793102400),
        ('voided-payment', 'customer-1', 'voided-sale', 2.75, 0, 1793102400)
    ''');
    raw.execute('PRAGMA user_version = 3');
    raw.dispose();

    database = AppDatabase(NativeDatabase(file));
    await database.customSelect('SELECT 1').get();

    final rows = await database
        .customSelect(
          'SELECT id, amount, is_voided FROM customer_payments ORDER BY id',
        )
        .get();
    expect(database.schemaVersion, 9);
    expect(rows, hasLength(2));
    expect(rows[0].data['id'], 'active-payment');
    expect(rows[0].data['amount'], 4.25);
    expect(rows[0].data['is_voided'], 0);
    expect(rows[1].data['id'], 'voided-payment');
    expect(rows[1].data['amount'], 2.75);
    expect(rows[1].data['is_voided'], 1);
  });
}
