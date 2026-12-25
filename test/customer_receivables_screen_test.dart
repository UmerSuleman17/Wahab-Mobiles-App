import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/features/customers/providers/customer_providers.dart';
import 'package:wm_app/features/reports/presentation/customer_receivables_screen.dart';
import 'package:wm_app/features/reports/providers/report_providers.dart';
import 'package:wm_app/services/report_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late List<ReceivableSaleData> rows;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    await database.into(database.customers).insert(
          CustomersCompanion.insert(
            id: 'customer-1',
            name: 'Ayesha Khan',
            createdAt: today,
          ),
        );
    await _insertCreditSale(
      database,
      id: 'due-today-sale',
      total: 50,
      received: 20,
      dueDate: today.add(const Duration(hours: 15)),
      createdAt: today,
    );
    await _insertCreditSale(
      database,
      id: 'overdue-sale',
      total: 40,
      received: 10,
      dueDate: today.subtract(const Duration(days: 1)),
      createdAt: today.subtract(const Duration(days: 2)),
    );
    await _insertCreditSale(
      database,
      id: 'paid-sale',
      total: 25,
      received: 25,
      dueDate: today,
      createdAt: today,
    );
    rows = await ReportService(database).getReceivableSales();
  });

  tearDown(() => database.close());

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receivableSalesProvider.overrideWith((ref) => Stream.value(rows)),
          customerCurrencyProvider.overrideWith((ref) async => 'PKR'),
        ],
        child: const MaterialApp(home: CustomerReceivablesScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('shows saved credit sales and filters by receivable status',
      (tester) async {
    await pumpScreen(tester);

    expect(find.textContaining('60.00'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(5));

    await tester.tap(find.text('Overdue').first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        find.byKey(const ValueKey('receivable-overdue-sale')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('receivable-due-today-sale')), findsNothing);
    expect(find.byKey(const ValueKey('receivable-paid-sale')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> _insertCreditSale(
  AppDatabase database, {
  required String id,
  required double total,
  required double received,
  required DateTime dueDate,
  required DateTime createdAt,
}) async {
  await database.into(database.sales).insert(
        SalesCompanion.insert(
          id: id,
          receiptId: Value('INV-$id'),
          customerId: const Value('customer-1'),
          total: total,
          amountReceived: Value(received),
          paymentMethod: PaymentMethod.cash.index,
          paymentStatus: received >= total
              ? PaymentStatus.paid.index
              : PaymentStatus.partiallyPaid.index,
          saleType: SaleType.credit.index,
          dueDate: Value(dueDate),
          createdAt: createdAt,
        ),
      );
}
