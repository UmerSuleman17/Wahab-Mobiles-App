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
    directory = await Directory.systemTemp.createTemp('wm-bank-accounts-');
  });

  tearDown(() async {
    await database.close();
    await directory.delete(recursive: true);
  });

  test('schema v8 stores only masked bank-account metadata', () async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();

    expect(database.schemaVersion, 9);
    final columns =
        await database.customSelect('PRAGMA table_info(bank_accounts)').get();
    final columnNames = columns.map((row) => row.data['name']).toSet();
    expect(
        columnNames,
        containsAll(<String>{
          'id',
          'bank_name',
          'account_holder',
          'masked_identifier',
          'nickname',
          'branch',
          'requires_reentry',
          'created_at',
          'updated_at',
        }));
    expect(columnNames, isNot(contains('account_number')));
    for (final table in [
      'sales',
      'purchases',
      'customer_payments',
      'supplier_payments',
      'expenses',
    ]) {
      final paymentColumns =
          await database.customSelect('PRAGMA table_info("$table")').get();
      expect(paymentColumns.map((row) => row.data['name']),
          contains('bank_account_id'));
    }
  });

  test('v5 upgrade preserves account metadata and adds nullable references',
      () async {
    final file = File('${directory.path}/legacy-v5.db');
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute('''
      CREATE TABLE bank_accounts (
        id TEXT NOT NULL PRIMARY KEY,
        bank_name TEXT NOT NULL,
        account_holder TEXT NOT NULL,
        masked_identifier TEXT NOT NULL,
        nickname TEXT,
        branch TEXT,
        requires_reentry INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    raw.execute("""
      INSERT INTO bank_accounts (
        id, bank_name, account_holder, masked_identifier, requires_reentry,
        created_at, updated_at
      ) VALUES ('bank-1', 'Example Bank', 'Shop Owner', '•••• 4321', 0,
        1793102400, 1793102400)
    """);
    for (final table in [
      'sales',
      'purchases',
      'customer_payments',
      'supplier_payments',
      'expenses',
    ]) {
      raw.execute('CREATE TABLE $table (id TEXT NOT NULL PRIMARY KEY)');
    }
    raw.execute('INSERT INTO sales (id) VALUES (\'legacy-sale\')');
    raw.execute('PRAGMA user_version = 5');
    raw.dispose();

    database = AppDatabase(NativeDatabase(file));
    await database.customSelect('SELECT 1').get();

    expect(database.schemaVersion, 9);
    final account = await database.select(database.bankAccounts).getSingle();
    expect(account.maskedIdentifier, '•••• 4321');
    expect(account.requiresReentry, isFalse);
    expect(
      (await database.customSelect('SELECT bank_account_id FROM sales').get())
          .single
          .data['bank_account_id'],
      isNull,
    );
    final foreignKeys =
        await database.customSelect('PRAGMA foreign_key_list(sales)').get();
    expect(
      foreignKeys.any((row) => row.data['table'] == 'bank_accounts'),
      isTrue,
    );
  });

  test('v4 migration preserves existing business and financial rows', () async {
    final file = File('${directory.path}/legacy.db');
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute(
        'CREATE TABLE business_entries (id TEXT PRIMARY KEY, name TEXT)');
    raw.execute('CREATE TABLE sales (id TEXT PRIMARY KEY, total REAL)');
    raw.execute('CREATE TABLE purchases (id TEXT PRIMARY KEY)');
    raw.execute('CREATE TABLE customer_payments (id TEXT PRIMARY KEY)');
    raw.execute('CREATE TABLE supplier_payments (id TEXT PRIMARY KEY)');
    raw.execute('CREATE TABLE expenses (id TEXT PRIMARY KEY)');
    raw.execute('CREATE TABLE cash_entries (id TEXT PRIMARY KEY, amount REAL)');
    raw.execute("INSERT INTO business_entries VALUES ('business-1', 'Shop')");
    raw.execute("INSERT INTO sales VALUES ('sale-1', 125.50)");
    raw.execute("INSERT INTO cash_entries VALUES ('cash-1', 50.25)");
    raw.execute('PRAGMA user_version = 4');
    raw.dispose();

    database = AppDatabase(NativeDatabase(file));
    await database.customSelect('SELECT 1').get();

    expect(database.schemaVersion, 9);
    expect(
      (await database.customSelect('SELECT name FROM business_entries').get())
          .single
          .data['name'],
      'Shop',
    );
    expect(
      (await database.customSelect('SELECT total FROM sales').get())
          .single
          .data['total'],
      125.5,
    );
    expect(
      (await database.customSelect('SELECT amount FROM cash_entries').get())
          .single
          .data['amount'],
      50.25,
    );
    expect(
      await database.customSelect('SELECT * FROM bank_accounts').get(),
      isEmpty,
    );
  });
}
