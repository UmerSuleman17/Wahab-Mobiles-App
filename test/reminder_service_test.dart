import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/services/reminder_service.dart';
import 'package:wm_app/services/whatsapp_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late ReminderService reminders;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    reminders = ReminderService(database, WhatsAppService());
  });

  tearDown(() async => database.close());

  Future<void> insertDueReminder() async {
    final now = DateTime.now();
    await database.into(database.customers).insert(
          CustomersCompanion.insert(
            id: 'customer-1',
            name: 'Test Customer',
            createdAt: now,
          ),
        );
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: 'sale-1',
            total: 100,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            saleType: SaleType.credit.index,
            customerId: const drift.Value('customer-1'),
            createdAt: now,
          ),
        );
    await database.into(database.reminders).insert(
          RemindersCompanion.insert(
            id: 'reminder-1',
            customerId: 'customer-1',
            saleId: 'sale-1',
            outstandingAmount: 100,
            scheduledAt: now.subtract(const Duration(minutes: 1)),
            status: ReminderStatus.scheduled.index,
            createdAt: now.subtract(const Duration(days: 1)),
          ),
        );
  }

  test('due reminders are listed without being recorded as sent', () async {
    await insertDueReminder();

    final due = await reminders.getDueReminders();

    expect(due.map((row) => row.id), ['reminder-1']);
    final row = await database.select(database.reminders).getSingle();
    expect(row.status, ReminderStatus.scheduled.index);
    expect(row.sentAt, isNull);
  });

  test('future reminders are not included in due reminders', () async {
    await insertDueReminder();
    final now = DateTime.now();
    await database.into(database.reminders).insert(
          RemindersCompanion.insert(
            id: 'reminder-future',
            customerId: 'customer-1',
            saleId: 'sale-1',
            outstandingAmount: 100,
            scheduledAt: now.add(const Duration(hours: 1)),
            status: ReminderStatus.scheduled.index,
            createdAt: now,
          ),
        );

    final due = await reminders.getDueReminders();

    expect(due.map((row) => row.id), ['reminder-1']);
    final future = await (database.select(database.reminders)
          ..where((row) => row.id.equals('reminder-future')))
        .getSingle();
    expect(future.status, ReminderStatus.scheduled.index);
    expect(future.sentAt, isNull);
  });
}
