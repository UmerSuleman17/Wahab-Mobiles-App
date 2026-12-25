import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/features/dashboard/providers/dashboard_providers.dart';
import 'package:wm_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';
import 'package:wm_app/services/report_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 12);

    await database.into(database.suppliers).insert(
          SuppliersCompanion.insert(
            id: 'supplier-1',
            name: 'Main Supplier',
            createdAt: today,
          ),
        );
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: 'purchase-1',
            supplierId: 'supplier-1',
            total: 120,
            amountPaid: const Value(20),
            paymentMethod: PaymentMethod.bank.index,
            paymentStatus: PaymentStatus.partiallyPaid.index,
            createdAt: today,
          ),
        );
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'product-low',
            name: 'Low stock phone',
            purchasePrice: 10,
            sellingPrice: 20,
            quantity: const Value(3),
            minStock: const Value(5),
            createdAt: today,
            updatedAt: today,
          ),
        );
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'product-out',
            name: 'Out of stock phone',
            purchasePrice: 10,
            sellingPrice: 20,
            quantity: const Value(0),
            minStock: const Value(5),
            createdAt: today,
            updatedAt: today,
          ),
        );

    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: 'sale-cash',
            receiptId: const Value('R-100'),
            total: 100,
            amountReceived: const Value(100),
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.paid.index,
            saleType: SaleType.cash.index,
            createdAt: today,
          ),
        );
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: 'sale-bank',
            receiptId: const Value('R-101'),
            total: 50,
            amountReceived: const Value(50),
            paymentMethod: PaymentMethod.bank.index,
            paymentStatus: PaymentStatus.paid.index,
            saleType: SaleType.cash.index,
            createdAt: today,
          ),
        );
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: 'sale-void',
            total: 900,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.paid.index,
            saleType: SaleType.cash.index,
            isVoided: const Value(true),
            createdAt: today,
          ),
        );
    await database.into(database.expenses).insert(
          ExpensesCompanion.insert(
            id: 'expense-1',
            category: ExpenseCategory.utilities.index,
            amount: 20,
            description: 'Shop utilities',
            paymentMethod: PaymentMethod.cash.index,
            createdAt: today,
          ),
        );
    await database.into(database.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: 'cash-sale-1',
            type: CashEntryType.cashSale.index,
            amount: 100,
            description: 'Cash sale',
            referenceId: const Value('sale-cash'),
            createdAt: today,
          ),
        );
    await database.into(database.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: 'cash-expense-1',
            type: CashEntryType.expense.index,
            amount: -20,
            description: 'Shop utilities',
            referenceId: const Value('expense-1'),
            createdAt: today,
          ),
        );
  });

  tearDown(() async => database.close());

  test('summary uses saved sales, cash, payables, stock, and activity',
      () async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);

    final summary = await container.read(dashboardSummaryProvider.future);

    expect(summary.salesToday.totalSales, 150);
    expect(summary.salesToday.count, 2);
    expect(summary.expectedCash, 80);
    expect(summary.expensesToday.totalExpenses, 20);
    expect(summary.supplierDue, 100);
    expect(summary.productCount, 2);
    expect(summary.unitsOnHand, 3);
    expect(summary.lowStockCount, 1);
    expect(summary.outOfStockCount, 1);
    expect(
      summary.recentActivity.map((record) => record.title),
      contains('Sale #R-101'),
    );
  });

  test('summary refreshes when a saved transaction invalidates history',
      () async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);

    final initial = await container.read(dashboardSummaryProvider.future);
    expect(initial.salesToday.totalSales, 150);

    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: 'sale-later',
            total: 25,
            amountReceived: const Value(25),
            paymentMethod: PaymentMethod.bank.index,
            paymentStatus: PaymentStatus.paid.index,
            saleType: SaleType.cash.index,
            createdAt: DateTime.now(),
          ),
        );
    container.invalidate(transactionHistoryProvider);

    final refreshed = await container.read(dashboardSummaryProvider.future);
    expect(refreshed.salesToday.totalSales, 175);
    expect(refreshed.expectedCash, 80);
  });

  test('summary reconciles outstanding, due-today, overdue, and customers',
      () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final customer in [
      ('customer-receivable-a', 'Ayesha'),
      ('customer-receivable-b', 'Bilal'),
    ]) {
      await database.into(database.customers).insert(
            CustomersCompanion.insert(
              id: customer.$1,
              name: customer.$2,
              createdAt: today,
            ),
          );
    }

    Future<void> addCreditSale({
      required String id,
      required String customerId,
      required double total,
      required double received,
      required DateTime dueDate,
    }) async {
      await database.into(database.sales).insert(
            SalesCompanion.insert(
              id: id,
              customerId: Value(customerId),
              total: total,
              amountReceived: Value(received),
              paymentMethod: PaymentMethod.cash.index,
              paymentStatus: received >= total
                  ? PaymentStatus.paid.index
                  : PaymentStatus.pending.index,
              saleType: SaleType.credit.index,
              dueDate: Value(dueDate),
              createdAt: today.add(const Duration(hours: 12)),
            ),
          );
    }

    await addCreditSale(
      id: 'credit-due-today',
      customerId: 'customer-receivable-a',
      total: 50,
      received: 0,
      dueDate: today.add(const Duration(hours: 15)),
    );
    await addCreditSale(
      id: 'credit-overdue',
      customerId: 'customer-receivable-a',
      total: 100,
      received: 20,
      dueDate: today.subtract(const Duration(days: 1)),
    );
    await addCreditSale(
      id: 'credit-pending',
      customerId: 'customer-receivable-b',
      total: 30,
      received: 10,
      dueDate: today.add(const Duration(days: 2)),
    );
    await addCreditSale(
      id: 'credit-paid',
      customerId: 'customer-receivable-b',
      total: 40,
      received: 40,
      dueDate: today,
    );

    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);
    final summary = await container.read(dashboardSummaryProvider.future);

    expect(summary.totalReceivables, 150);
    expect(summary.dueTodayReceivables, 50);
    expect(summary.overdueReceivables, 80);
    expect(summary.customersWithReceivables, 2);
  });

  testWidgets('dashboard shows saved receivable summary and report action',
      (tester) async {
    const summary = DashboardSummary(
      salesToday: SalesReportData(totalSales: 0, count: 0),
      expensesToday: ExpenseReportData(totalExpenses: 0, count: 0),
      expectedCash: 0,
      supplierDue: 0,
      totalReceivables: 150,
      dueTodayReceivables: 50,
      overdueReceivables: 80,
      customersWithReceivables: 2,
      productCount: 0,
      unitsOnHand: 0,
      lowStockCount: 0,
      outOfStockCount: 0,
      recentActivity: [],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardSummaryProvider.overrideWith((ref) async => summary),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Money to receive'), findsOneWidget);
    expect(find.byKey(const ValueKey('dashboard-total-receivables')),
        findsOneWidget);
    expect(find.text('2 customers with outstanding balances'), findsOneWidget);
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('View receivables'), findsOneWidget);
  });
}
