import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/services/report_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late ReportService reports;
  final start = DateTime(2026, 10, 1);
  final end = DateTime(2026, 10, 31, 23, 59, 59, 999);

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    reports = ReportService(database);
    final current = DateTime(2026, 10, 10, 12);
    final outside = DateTime(2026, 9, 30, 12);

    await database.into(database.suppliers).insert(
          SuppliersCompanion.insert(
            id: 'supplier-1',
            name: 'Main Supplier',
            createdAt: current,
          ),
        );
    await database.into(database.customers).insert(
          CustomersCompanion.insert(
            id: 'customer-1',
            name: 'Credit Customer',
            createdAt: current,
          ),
        );
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'product-1',
            name: 'Phone',
            purchasePrice: 10,
            sellingPrice: 20,
            quantity: const Value(3),
            createdAt: current,
            updatedAt: current,
          ),
        );
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'variant-1',
            productId: 'product-1',
            ram: const Value('8 GB'),
            storage: const Value('128 GB'),
            color: const Value('Black'),
            purchasePrice: 12,
            sellingPrice: 22,
            quantity: const Value(3),
            isDefault: const Value(true),
            createdAt: current,
            updatedAt: current,
          ),
        );

    for (final sale in [
      _sale('sale-cash', 100, current, method: PaymentMethod.cash),
      _sale('sale-bank', 50, current, method: PaymentMethod.bank),
      _sale(
        'sale-credit',
        200,
        current,
        method: PaymentMethod.cash,
        saleType: SaleType.credit,
        status: PaymentStatus.partiallyPaid,
        received: 40,
        customerId: const Value('customer-1'),
      ),
      _sale('sale-void', 600, current, voided: true),
      _sale('sale-outside', 900, outside),
    ]) {
      await database.into(database.sales).insert(sale);
    }

    for (final purchase in [
      _purchase(
        'purchase-bank',
        80,
        30,
        current,
        method: PaymentMethod.bank,
      ),
      _purchase(
        'purchase-pending',
        40,
        0,
        current,
        method: PaymentMethod.cash,
        status: PaymentStatus.pending,
      ),
      _purchase('purchase-void', 500, 0, current, voided: true),
      _purchase('purchase-outside', 700, 0, outside),
    ]) {
      await database.into(database.purchases).insert(purchase);
    }
    await database.into(database.supplierPayments).insert(
          SupplierPaymentsCompanion.insert(
            id: 'supplier-payment-1',
            supplierId: 'supplier-1',
            amount: 10,
            paymentMethod: PaymentMethod.bank.index,
            createdAt: current,
          ),
        );

    for (final expense in [
      _expense('expense-cash', 25, current, PaymentMethod.cash),
      _expense('expense-card', 12, current, PaymentMethod.creditCard),
      _expense('expense-void', 500, current, PaymentMethod.cash, voided: true),
      _expense('expense-outside', 700, outside, PaymentMethod.cash),
    ]) {
      await database.into(database.expenses).insert(expense);
    }

    for (final entry in [
      _cash('cash-sale', 100, CashEntryType.cashSale, current),
      _cash('customer-cash', 40, CashEntryType.customerPayment, current),
      _cash('cash-expense', -25, CashEntryType.expense, current),
    ]) {
      await database.into(database.cashEntries).insert(entry);
    }
    for (final transaction in [
      _stock(
        'stock-in',
        4,
        StockTransactionType.stockIn,
        current,
        variantId: 'variant-1',
      ),
      _stock(
        'stock-out',
        -1,
        StockTransactionType.stockOut,
        current,
        variantId: 'variant-1',
      ),
      _stock('stock-outside', 9, StockTransactionType.stockIn, outside),
    ]) {
      await database.into(database.stockTransactions).insert(transaction);
    }
  });

  tearDown(() async => database.close());

  test('date-filtered reports exclude voids and reconcile to source records',
      () async {
    final sales =
        await reports.getReportDetail(ReportType.dailySales, start, end);
    final purchases =
        await reports.getReportDetail(ReportType.dailyPurchases, start, end);
    final expenses =
        await reports.getReportDetail(ReportType.expenses, start, end);
    final cash = await reports.getReportDetail(ReportType.cashFlow, start, end);
    final inventory =
        await reports.getReportDetail(ReportType.inventoryMovement, start, end);

    expect(sales.metrics.single.value, 350);
    expect(sales.rows, hasLength(3));
    expect(sales.rows.map((row) => row.description),
        contains(contains('Bank Transfer')));
    expect(sales.rows.map((row) => row.description),
        contains(contains('Credit sale')));

    expect(purchases.metrics.single.value, 120);
    expect(purchases.rows, hasLength(2));
    expect(purchases.rows.map((row) => row.description),
        contains(contains('Bank Transfer')));

    expect(expenses.metrics.single.value, 37);
    expect(expenses.rows, hasLength(2));
    expect(expenses.rows.map((row) => row.description),
        contains(contains('Credit Card')));

    expect(cash.metrics.map((metric) => metric.value), [140, 25, 115]);
    expect(cash.rows, hasLength(3));
    expect(inventory.metrics.single.value, 3);
    expect(inventory.rows, hasLength(2));
    expect(inventory.rows.first.description, contains('8 GB · 128 GB · Black'));
  });

  test('balance and stock reports use saved current state', () async {
    final suppliers = await reports.getReportDetail(
      ReportType.supplierBalances,
      start,
      end,
    );
    final customers = await reports.getReportDetail(
      ReportType.customerReceivables,
      start,
      end,
    );
    final stock =
        await reports.getReportDetail(ReportType.stockSummary, start, end);

    expect(suppliers.metrics.single.value, 780);
    expect(suppliers.isCurrentSnapshot, isTrue);
    expect(suppliers.rows.single.description, 'Main Supplier');
    expect(customers.metrics.single.value, 160);
    expect(customers.rows.single.description, 'Credit Customer');
    expect(stock.metrics.last.value, 36);
    expect(stock.rows.single.description,
        contains('Phone · 8 GB · 128 GB · Black'));
  });

  test('credit receivables classify paid, pending, due today, and overdue',
      () async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final sale in [
      _sale(
        'receivable-overdue',
        100,
        today.subtract(const Duration(days: 2)),
        saleType: SaleType.credit,
        status: PaymentStatus.partiallyPaid,
        received: 20,
        customerId: const Value('customer-1'),
        dueDate: Value(today.subtract(const Duration(days: 1))),
      ),
      _sale(
        'receivable-due-today',
        30,
        today,
        saleType: SaleType.credit,
        status: PaymentStatus.pending,
        received: 0,
        customerId: const Value('customer-1'),
        dueDate: Value(today.add(const Duration(hours: 18))),
      ),
      _sale(
        'receivable-pending',
        80,
        today,
        saleType: SaleType.credit,
        status: PaymentStatus.partiallyPaid,
        received: 10,
        customerId: const Value('customer-1'),
        dueDate: Value(today.add(const Duration(days: 2))),
      ),
      _sale(
        'receivable-paid',
        50,
        today,
        saleType: SaleType.credit,
        status: PaymentStatus.paid,
        received: 50,
        customerId: const Value('customer-1'),
        dueDate: Value(today),
      ),
      _sale(
        'receivable-voided',
        999,
        today,
        saleType: SaleType.credit,
        received: 0,
        customerId: const Value('customer-1'),
        dueDate: Value(today),
        voided: true,
      ),
    ]) {
      await database.into(database.sales).insert(sale);
    }

    final receivables = await reports.getReceivableSales();
    final byId = {for (final row in receivables) row.sale.id: row};

    expect(byId['receivable-overdue']!.status, ReceivableStatus.overdue);
    expect(byId['receivable-overdue']!.remaining, 80);
    expect(byId['receivable-due-today']!.status, ReceivableStatus.dueToday);
    expect(byId['receivable-pending']!.status, ReceivableStatus.pending);
    expect(byId['receivable-paid']!.status, ReceivableStatus.paid);
    expect(byId.containsKey('receivable-voided'), isFalse);
  });

  test('receivables stream emits the saved snapshot', () async {
    final rows = await reports
        .watchReceivableSales()
        .first
        .timeout(const Duration(seconds: 3));

    expect(rows.map((row) => row.sale.id), contains('sale-credit'));
  });
}

SalesCompanion _sale(
  String id,
  double total,
  DateTime createdAt, {
  PaymentMethod method = PaymentMethod.cash,
  SaleType saleType = SaleType.cash,
  PaymentStatus status = PaymentStatus.paid,
  double received = 100,
  Value<String?> customerId = const Value.absent(),
  Value<DateTime?> dueDate = const Value.absent(),
  bool voided = false,
}) =>
    SalesCompanion.insert(
      id: id,
      receiptId: Value('INV-$id'),
      customerId: customerId,
      total: total,
      amountReceived: Value(received),
      paymentMethod: method.index,
      paymentStatus: status.index,
      saleType: saleType.index,
      dueDate: dueDate,
      isVoided: Value(voided),
      createdAt: createdAt,
    );

PurchasesCompanion _purchase(
  String id,
  double total,
  double paid,
  DateTime createdAt, {
  PaymentMethod method = PaymentMethod.cash,
  PaymentStatus status = PaymentStatus.paid,
  bool voided = false,
}) =>
    PurchasesCompanion.insert(
      id: id,
      supplierId: 'supplier-1',
      receiptId: Value('PUR-$id'),
      total: total,
      amountPaid: Value(paid),
      paymentMethod: method.index,
      paymentStatus: status.index,
      isVoided: Value(voided),
      createdAt: createdAt,
    );

ExpensesCompanion _expense(
  String id,
  double amount,
  DateTime createdAt,
  PaymentMethod method, {
  bool voided = false,
}) =>
    ExpensesCompanion.insert(
      id: id,
      category: ExpenseCategory.transport.index,
      amount: amount,
      description: 'Delivery',
      paymentMethod: method.index,
      isVoided: Value(voided),
      createdAt: createdAt,
    );

CashEntriesCompanion _cash(
  String id,
  double amount,
  CashEntryType type,
  DateTime createdAt,
) =>
    CashEntriesCompanion.insert(
      id: id,
      type: type.index,
      amount: amount,
      description: id,
      createdAt: createdAt,
    );

StockTransactionsCompanion _stock(
  String id,
  double quantity,
  StockTransactionType type,
  DateTime createdAt, {
  String? variantId,
}) =>
    StockTransactionsCompanion.insert(
      id: id,
      productId: 'product-1',
      variantId: Value(variantId),
      type: type.index,
      quantity: quantity,
      unitPrice: 10,
      total: quantity * 10,
      createdAt: createdAt,
    );
