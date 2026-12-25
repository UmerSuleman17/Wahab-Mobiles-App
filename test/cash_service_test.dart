import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/services/cash_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late CashService cash;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    cash = CashService(database);
  });

  tearDown(() async => database.close());

  test('daily totals reconcile signed entries and prior cash', () async {
    final date = DateTime(2026, 10, 27);
    for (final (id, type, amount, at) in [
      (
        'prior',
        CashEntryType.openingBalance,
        50000.0,
        date.subtract(const Duration(hours: 1))
      ),
      ('sale', CashEntryType.cashSale, 25000.0, date),
      ('income', CashEntryType.otherIncome, 5000.0, date),
      ('tea', CashEntryType.expense, -500.0, date),
      ('purchase', CashEntryType.cashPurchase, -2000.0, date),
      ('other', CashEntryType.otherExpense, -3000.0, date),
      ('reversal', CashEntryType.adjustment, 100.0, date),
      ('refund', CashEntryType.cashSale, -100.0, date),
    ]) {
      await database.into(database.cashEntries).insert(
            CashEntriesCompanion.insert(
              id: id,
              type: type.index,
              amount: amount,
              description: id,
              createdAt: at,
            ),
          );
    }
    final summary = await cash.getDailyCashSummary(date);
    expect(summary.openingBalance, 50000);
    expect(summary.cashSales, 24900);
    expect(summary.totalIncoming, 80100);
    expect(summary.totalOutgoing, 5600);
    expect(summary.expectedClosing, 74500);
    expect(
        summary.expectedClosing,
        summary.openingBalance +
            summary.entries
                .fold<double>(0, (sum, entry) => sum + entry.amount));
  });

  test('cash close rejects negative and non-finite drawer counts', () async {
    for (final amount in [-0.01, double.nan, double.infinity]) {
      await expectLater(
        cash.closeDay(DateTime(2026, 10, 27), amount),
        throwsA(isA<ValidationException>()),
      );
    }

    expect(await database.select(database.cashClosings).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('cash close stores expected/count difference with its audit record',
      () async {
    await database.into(database.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: 'opening-1',
            type: CashEntryType.openingBalance.index,
            amount: 1000,
            description: 'Opening balance',
            createdAt: DateTime(2026, 10, 26, 8),
          ),
        );
    await database.into(database.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: 'sale-1',
            type: CashEntryType.cashSale.index,
            amount: 500,
            description: 'Cash sale',
            createdAt: DateTime(2026, 10, 27, 10),
          ),
        );
    await database.into(database.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: 'expense-1',
            type: CashEntryType.expense.index,
            amount: -100,
            description: 'Cash expense',
            createdAt: DateTime(2026, 10, 27, 12),
          ),
        );

    await cash.closeDay(
      DateTime(2026, 10, 27, 17),
      1395,
      notes: 'Counted drawer',
    );

    final close = await database.select(database.cashClosings).getSingle();
    expect(close.businessDate, DateTime(2026, 10, 27));
    expect(close.openingBalance, 1000);
    expect(close.expectedClosing, 1400);
    expect(close.actualClosing, 1395);
    expect(close.difference, -5);
    expect(close.notes, 'Counted drawer');
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('reclosing a day records an update with the previous count', () async {
    final date = DateTime(2026, 10, 27);
    await cash.closeDay(date, 0, notes: 'First count');
    await cash.closeDay(date, 10, notes: 'Recount');

    expect(await database.select(database.cashClosings).get(), hasLength(1));
    final history = await database.select(database.auditEntries).get();
    expect(history, hasLength(2));
    expect(history.last.action, AuditAction.update.index);
    expect(history.last.previousValue, contains('Notes: First count'));
    expect(history.last.newValue, contains('Actual: 10.0'));
  });

  test('failed close audit rolls back the cash closing row', () async {
    await database.customStatement('''
      CREATE TRIGGER reject_cash_close_audit
      BEFORE INSERT ON audit_entries
      BEGIN
        SELECT RAISE(ABORT, 'audit unavailable');
      END;
    ''');

    await expectLater(
      cash.closeDay(DateTime(2026, 10, 27), 0),
      throwsA(anything),
    );

    expect(await database.select(database.cashClosings).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });
}
