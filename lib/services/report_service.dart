import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';

class ReportMetric {
  const ReportMetric({
    required this.label,
    required this.value,
    this.isCurrency = true,
  });

  final String label;
  final double value;
  final bool isCurrency;
}

class ReportDetailRow {
  const ReportDetailRow({
    required this.description,
    required this.amount,
    this.date,
    this.isCurrency = true,
  });

  final DateTime? date;
  final String description;
  final double amount;
  final bool isCurrency;
}

class ReportDetailData {
  const ReportDetailData({
    required this.title,
    required this.metrics,
    required this.rows,
    this.isCurrentSnapshot = false,
  });

  final String title;
  final List<ReportMetric> metrics;
  final List<ReportDetailRow> rows;
  final bool isCurrentSnapshot;
}

class SalesReportData {
  const SalesReportData({required this.totalSales, required this.count});
  final double totalSales;
  final int count;
}

class PurchasesReportData {
  const PurchasesReportData(
      {required this.totalPurchases, required this.count});
  final double totalPurchases;
  final int count;
}

class ExpenseReportData {
  const ExpenseReportData({required this.totalExpenses, required this.count});
  final double totalExpenses;
  final int count;
}

class CashFlowReportData {
  const CashFlowReportData({
    required this.inflow,
    required this.outflow,
    required this.net,
  });
  final double inflow;
  final double outflow;
  final double net;
}

class SupplierBalanceData {
  const SupplierBalanceData({
    required this.supplierId,
    required this.name,
    required this.balance,
  });
  final String supplierId;
  final String name;
  final double balance;
}

class CustomerReceivableData {
  const CustomerReceivableData({
    required this.customerId,
    required this.name,
    required this.balance,
  });
  final String customerId;
  final String name;
  final double balance;
}

enum ReceivableStatus { pending, dueToday, overdue, paid }

class ReceivableSaleData {
  const ReceivableSaleData({
    required this.sale,
    required this.customerName,
    required this.remaining,
    required this.status,
  });

  final Sale sale;
  final String customerName;
  final double remaining;
  final ReceivableStatus status;
}

class StockSummaryData {
  const StockSummaryData({
    required this.totalItems,
    required this.totalValue,
    required this.lowStockItems,
  });
  final int totalItems;
  final double totalValue;
  final int lowStockItems;
}

class ReportService {
  ReportService(this._db);

  final AppDatabase _db;

  // shortcut: no midnight refresh, add a midnight tick if the screen must stay live overnight.
  Stream<List<ReceivableSaleData>> watchReceivableSales() {
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: {_db.sales, _db.customers},
        )
        .watch()
        .asyncMap((_) => getReceivableSales());
  }

  Future<List<ReceivableSaleData>> getReceivableSales() async {
    final rows = await (_db.select(_db.sales).join([
      leftOuterJoin(
        _db.customers,
        _db.customers.id.equalsExp(_db.sales.customerId),
      ),
    ])
          ..where(_db.sales.saleType.equals(SaleType.credit.index) &
              _db.sales.isVoided.equals(false))
          ..orderBy([OrderingTerm.desc(_db.sales.createdAt)]))
        .get();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return rows.map((row) {
      final sale = row.readTable(_db.sales);
      final customer = row.readTableOrNull(_db.customers);
      final rawRemaining = roundMoney(sale.total - sale.amountReceived);
      final remaining = rawRemaining > 0 ? rawRemaining : 0.0;
      final due = sale.dueDate;
      final dueDay =
          due == null ? null : DateTime(due.year, due.month, due.day);
      final status = remaining <= 0.009
          ? ReceivableStatus.paid
          : dueDay != null && dueDay.isBefore(today)
              ? ReceivableStatus.overdue
              : dueDay == today
                  ? ReceivableStatus.dueToday
                  : ReceivableStatus.pending;
      return ReceivableSaleData(
        sale: sale,
        customerName: customer?.name ?? 'Unknown customer',
        remaining: remaining,
        status: status,
      );
    }).toList(growable: false);
  }

  Future<ReportDetailData> getReportDetail(
    ReportType type,
    DateTime start,
    DateTime end,
  ) async {
    return switch (type) {
      ReportType.dailySales => _getSalesDetail(start, end),
      ReportType.dailyPurchases => _getPurchasesDetail(start, end),
      ReportType.expenses => _getExpensesDetail(start, end),
      ReportType.cashFlow => _getCashFlowDetail(start, end),
      ReportType.inventoryMovement => _getInventoryMovementDetail(start, end),
      ReportType.supplierBalances => _getSupplierBalancesDetail(),
      ReportType.customerReceivables => _getCustomerReceivablesDetail(),
      ReportType.stockSummary => _getStockSummaryDetail(),
    };
  }

  Future<ReportDetailData> _getSalesDetail(DateTime start, DateTime end) async {
    final rows = await (_db.select(_db.sales)
          ..where((t) =>
              t.createdAt.isBetweenValues(start, end) &
              t.isVoided.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    final detailRows = rows
        .map((sale) => ReportDetailRow(
              date: sale.createdAt,
              description: _saleDescription(sale),
              amount: sale.total,
            ))
        .toList();
    return ReportDetailData(
      title: 'Daily Sales',
      metrics: [
        ReportMetric(
          label: 'Total sales',
          value: roundMoney(detailRows.fold(0, (sum, row) => sum + row.amount)),
        ),
      ],
      rows: detailRows,
    );
  }

  Future<ReportDetailData> _getPurchasesDetail(
    DateTime start,
    DateTime end,
  ) async {
    final purchases = await (_db.select(_db.purchases)
          ..where((t) =>
              t.createdAt.isBetweenValues(start, end) &
              t.isVoided.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    final supplierRows = await _db.select(_db.suppliers).get();
    final supplierNames = {for (final row in supplierRows) row.id: row.name};
    final detailRows = purchases
        .map((purchase) => ReportDetailRow(
              date: purchase.createdAt,
              description: _purchaseDescription(
                purchase,
                supplierNames[purchase.supplierId],
              ),
              amount: purchase.total,
            ))
        .toList();
    return ReportDetailData(
      title: 'Daily Purchases',
      metrics: [
        ReportMetric(
          label: 'Total purchases',
          value: roundMoney(detailRows.fold(0, (sum, row) => sum + row.amount)),
        ),
      ],
      rows: detailRows,
    );
  }

  Future<ReportDetailData> _getExpensesDetail(
    DateTime start,
    DateTime end,
  ) async {
    final expenses = await (_db.select(_db.expenses)
          ..where((t) =>
              t.createdAt.isBetweenValues(start, end) &
              t.isVoided.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    final detailRows = expenses
        .map((expense) => ReportDetailRow(
              date: expense.createdAt,
              description: _expenseDescription(expense),
              amount: expense.amount,
            ))
        .toList();
    return ReportDetailData(
      title: 'Expenses',
      metrics: [
        ReportMetric(
          label: 'Total expenses',
          value: roundMoney(detailRows.fold(0, (sum, row) => sum + row.amount)),
        ),
      ],
      rows: detailRows,
    );
  }

  Future<ReportDetailData> _getCashFlowDetail(
    DateTime start,
    DateTime end,
  ) async {
    final entries = await (_db.select(_db.cashEntries)
          ..where((t) => t.createdAt.isBetweenValues(start, end))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    var inflow = 0.0;
    var outflow = 0.0;
    for (final entry in entries) {
      if (entry.amount >= 0) {
        inflow += entry.amount;
      } else {
        outflow += entry.amount.abs();
      }
    }
    return ReportDetailData(
      title: 'Cash Flow',
      metrics: [
        ReportMetric(label: 'Cash inflow', value: roundMoney(inflow)),
        ReportMetric(label: 'Cash outflow', value: roundMoney(outflow)),
        ReportMetric(
            label: 'Net cash flow', value: roundMoney(inflow - outflow)),
      ],
      rows: entries
          .map((entry) => ReportDetailRow(
                date: entry.createdAt,
                description: _cashEntryDescription(entry),
                amount: entry.amount,
              ))
          .toList(),
    );
  }

  Future<ReportDetailData> _getInventoryMovementDetail(
    DateTime start,
    DateTime end,
  ) async {
    final movements = await (_db.select(_db.stockTransactions)
          ..where((t) => t.createdAt.isBetweenValues(start, end))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
    final products = await _db.select(_db.products).get();
    final productNames = {
      for (final product in products) product.id: product.name
    };
    final variants = await _db.select(_db.productVariants).get();
    final variantLabels = {
      for (final variant in variants) variant.id: _variantLabel(variant)
    };
    final detailRows = movements
        .map((movement) => ReportDetailRow(
              date: movement.createdAt,
              description: [
                productNames[movement.productId] ?? 'Unknown product',
                if (movement.variantId != null)
                  variantLabels[movement.variantId!] ?? 'Variant',
                _stockTypeLabel(movement.type),
                if (movement.reason != null) movement.reason!,
              ].join(' · '),
              amount: movement.quantity,
              isCurrency: false,
            ))
        .toList();
    return ReportDetailData(
      title: 'Inventory Movement',
      metrics: [
        ReportMetric(
          label: 'Net quantity movement',
          value: roundMoney(detailRows.fold(0, (sum, row) => sum + row.amount)),
          isCurrency: false,
        ),
      ],
      rows: detailRows,
    );
  }

  Future<ReportDetailData> _getSupplierBalancesDetail() async {
    final balances = await getSupplierBalances();
    return ReportDetailData(
      title: 'Supplier Balances',
      isCurrentSnapshot: true,
      metrics: [
        ReportMetric(
          label: 'Total payable',
          value: roundMoney(balances.fold(0, (sum, row) => sum + row.balance)),
        ),
      ],
      rows: balances
          .map((row) => ReportDetailRow(
                description: row.name,
                amount: row.balance,
              ))
          .toList(),
    );
  }

  Future<ReportDetailData> _getCustomerReceivablesDetail() async {
    final balances = await getCustomerReceivables();
    return ReportDetailData(
      title: 'Customer Receivables',
      isCurrentSnapshot: true,
      metrics: [
        ReportMetric(
          label: 'Total outstanding',
          value: roundMoney(balances.fold(0, (sum, row) => sum + row.balance)),
        ),
      ],
      rows: balances
          .map((row) => ReportDetailRow(
                description: row.name,
                amount: row.balance,
              ))
          .toList(),
    );
  }

  Future<ReportDetailData> _getStockSummaryDetail() async {
    final products = await _db.select(_db.products).get();
    final variants = await _db.select(_db.productVariants).get();
    final variantsByProduct = <String, List<ProductVariant>>{};
    for (final variant in variants) {
      variantsByProduct.putIfAbsent(variant.productId, () => []).add(variant);
    }
    final summary = await getStockSummary();
    final rows = <ReportDetailRow>[];
    for (final product in products) {
      final productVariants = variantsByProduct[product.id] ?? const [];
      if (productVariants.isEmpty) {
        rows.add(ReportDetailRow(
          description:
              '${product.name} · ${roundMoney(product.quantity)} in stock',
          amount: roundMoney(product.quantity * product.purchasePrice),
        ));
      } else {
        for (final variant in productVariants) {
          rows.add(ReportDetailRow(
            description: '${product.name} · ${_variantLabel(variant)} · '
                '${roundMoney(variant.quantity)} in stock',
            amount: roundMoney(variant.quantity * variant.purchasePrice),
          ));
        }
      }
    }
    return ReportDetailData(
      title: 'Stock Summary',
      isCurrentSnapshot: true,
      metrics: [
        ReportMetric(
          label: 'Products',
          value: summary.totalItems.toDouble(),
          isCurrency: false,
        ),
        ReportMetric(
          label: 'Low stock',
          value: summary.lowStockItems.toDouble(),
          isCurrency: false,
        ),
        ReportMetric(label: 'Stock value', value: summary.totalValue),
      ],
      rows: rows,
    );
  }

  String _saleDescription(Sale sale) {
    final reference = sale.receiptId ?? _shortId(sale.id);
    final saleType =
        sale.saleType >= 0 && sale.saleType < SaleType.values.length
            ? SaleType.values[sale.saleType]
            : null;
    final payment = sale.amountReceived <= 0
        ? 'No payment yet'
        : saleType == SaleType.credit
            ? 'Credit sale'
            : _paymentMethodLabel(sale.paymentMethod);
    return '$reference · ${_paymentStatusLabel(sale.paymentStatus)} · $payment';
  }

  String _purchaseDescription(Purchase purchase, String? supplier) {
    final reference = purchase.receiptId ?? _shortId(purchase.id);
    final payment = purchase.amountPaid <= 0
        ? 'No payment yet'
        : _paymentMethodLabel(purchase.paymentMethod);
    return '${supplier ?? 'Supplier'} · $reference · '
        '${_paymentStatusLabel(purchase.paymentStatus)} · $payment';
  }

  String _expenseDescription(Expense expense) {
    final category = expense.category >= 0 &&
            expense.category < ExpenseCategory.values.length
        ? _titleCase(ExpenseCategory.values[expense.category].name)
        : 'Expense';
    final method = _paymentMethodLabel(expense.paymentMethod);
    final reference =
        expense.reference == null ? '' : ' · ${expense.reference}';
    return '$category · ${expense.description} · $method$reference';
  }

  String _cashEntryDescription(CashEntry entry) {
    final type = entry.type >= 0 && entry.type < CashEntryType.values.length
        ? _titleCase(CashEntryType.values[entry.type].name)
        : 'Cash entry';
    return entry.description.isEmpty ? type : '${entry.description} · $type';
  }

  String _paymentMethodLabel(int index) =>
      index >= 0 && index < PaymentMethod.values.length
          ? PaymentMethod.values[index].label
          : 'Unknown method';

  String _paymentStatusLabel(int index) =>
      index >= 0 && index < PaymentStatus.values.length
          ? _titleCase(PaymentStatus.values[index].name)
          : 'Unknown status';

  String _stockTypeLabel(int index) =>
      index >= 0 && index < StockTransactionType.values.length
          ? _titleCase(StockTransactionType.values[index].name)
          : 'Stock movement';

  String _titleCase(String value) {
    final spaced = value.replaceAllMapped(
      RegExp(r'([a-z0-9])([A-Z])'),
      (match) => '${match[1]} ${match[2]}',
    );
    return spaced
        .split(' ')
        .map((part) => part.isEmpty
            ? part
            : '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  String _variantLabel(ProductVariant variant) {
    final sku = variant.sku?.trim();
    final barcode = variant.barcode?.trim();
    final parts = <String>[
      if (variant.ram?.trim().isNotEmpty ?? false) variant.ram!.trim(),
      if (variant.storage?.trim().isNotEmpty ?? false) variant.storage!.trim(),
      if (variant.color?.trim().isNotEmpty ?? false) variant.color!.trim(),
      if (sku?.isNotEmpty ?? false) 'SKU $sku',
      if ((sku == null || sku.isEmpty) && (barcode?.isNotEmpty ?? false))
        'Barcode $barcode',
    ];
    if (parts.isNotEmpty) return parts.join(' · ');
    return variant.isDefault ? 'Default variant' : 'Variant';
  }

  String _shortId(String id) => id.length <= 8 ? id : id.substring(0, 8);

  Future<SalesReportData> getSalesReport(DateTime start, DateTime end) async {
    final sumExpr = _db.sales.total.sum();
    final countExpr = _db.sales.id.count();

    final row = await (_db.selectOnly(_db.sales)
          ..addColumns([sumExpr, countExpr])
          ..where(_db.sales.createdAt.isBetweenValues(start, end) &
              _db.sales.isVoided.equals(false)))
        .getSingle();

    return SalesReportData(
      totalSales: roundMoney(row.read(sumExpr) ?? 0.0),
      count: row.read(countExpr) ?? 0,
    );
  }

  Future<PurchasesReportData> getPurchasesReport(
    DateTime start,
    DateTime end,
  ) async {
    final sumExpr = _db.purchases.total.sum();
    final countExpr = _db.purchases.id.count();

    final row = await (_db.selectOnly(_db.purchases)
          ..addColumns([sumExpr, countExpr])
          ..where(_db.purchases.createdAt.isBetweenValues(start, end) &
              _db.purchases.isVoided.equals(false)))
        .getSingle();

    return PurchasesReportData(
      totalPurchases: roundMoney(row.read(sumExpr) ?? 0.0),
      count: row.read(countExpr) ?? 0,
    );
  }

  Future<ExpenseReportData> getExpenseReport(
    DateTime start,
    DateTime end,
  ) async {
    final sumExpr = _db.expenses.amount.sum();
    final countExpr = _db.expenses.id.count();

    final row = await (_db.selectOnly(_db.expenses)
          ..addColumns([sumExpr, countExpr])
          ..where(_db.expenses.createdAt.isBetweenValues(start, end) &
              _db.expenses.isVoided.equals(false)))
        .getSingle();

    return ExpenseReportData(
      totalExpenses: roundMoney(row.read(sumExpr) ?? 0.0),
      count: row.read(countExpr) ?? 0,
    );
  }

  Future<CashFlowReportData> getCashFlowReport(
    DateTime start,
    DateTime end,
  ) async {
    final entries = await (_db.select(_db.cashEntries)
          ..where((t) => t.createdAt.isBetweenValues(start, end)))
        .get();

    double inflow = 0;
    double outflow = 0;

    for (final e in entries) {
      if (e.amount > 0) {
        inflow += e.amount;
      } else {
        outflow += e.amount.abs();
      }
    }

    return CashFlowReportData(
      inflow: roundMoney(inflow),
      outflow: roundMoney(outflow),
      net: roundMoney(inflow - outflow),
    );
  }

  Future<List<SupplierBalanceData>> getSupplierBalances() async {
    final suppliers = await (_db.select(_db.suppliers)).get();
    final result = <SupplierBalanceData>[];

    for (final supplier in suppliers) {
      final purchaseRow = await (_db.selectOnly(_db.purchases)
            ..addColumns(
                [_db.purchases.total.sum(), _db.purchases.amountPaid.sum()])
            ..where(_db.purchases.supplierId.equals(supplier.id) &
                _db.purchases.isVoided.equals(false)))
          .getSingle();

      final totalPurchases = purchaseRow.read(_db.purchases.total.sum()) ?? 0.0;
      final paidAtPurchase =
          purchaseRow.read(_db.purchases.amountPaid.sum()) ?? 0.0;

      final paymentRow = await (_db.selectOnly(_db.supplierPayments)
            ..addColumns([_db.supplierPayments.amount.sum()])
            ..where(_db.supplierPayments.supplierId.equals(supplier.id) &
                _db.supplierPayments.isVoided.equals(false)))
          .getSingle();

      final separatePayments =
          paymentRow.read(_db.supplierPayments.amount.sum()) ?? 0.0;

      final balance =
          roundMoney(totalPurchases - paidAtPurchase - separatePayments);

      result.add(SupplierBalanceData(
        supplierId: supplier.id,
        name: supplier.name,
        balance: balance,
      ));
    }

    return result;
  }

  Future<List<CustomerReceivableData>> getCustomerReceivables() async {
    final customers = await (_db.select(_db.customers)).get();
    final result = <CustomerReceivableData>[];

    for (final customer in customers) {
      final saleRow = await (_db.selectOnly(_db.sales)
            ..addColumns(
                [_db.sales.total.sum(), _db.sales.amountReceived.sum()])
            ..where(_db.sales.customerId.equals(customer.id) &
                _db.sales.isVoided.equals(false)))
          .getSingle();

      final totalSales = saleRow.read(_db.sales.total.sum()) ?? 0.0;
      final received = saleRow.read(_db.sales.amountReceived.sum()) ?? 0.0;
      final balance = roundMoney(totalSales - received);

      result.add(CustomerReceivableData(
        customerId: customer.id,
        name: customer.name,
        balance: balance,
      ));
    }

    return result;
  }

  Future<StockSummaryData> getStockSummary() async {
    final products = await (_db.select(_db.products)).get();
    final variants = await (_db.select(_db.productVariants)).get();
    final variantsByProduct = <String, List<ProductVariant>>{};
    for (final variant in variants) {
      variantsByProduct.putIfAbsent(variant.productId, () => []).add(variant);
    }
    int lowStockCount = 0;
    double totalVal = 0;

    for (final p in products) {
      final productVariants = variantsByProduct[p.id];
      if (productVariants == null || productVariants.isEmpty) {
        totalVal += p.quantity * p.purchasePrice;
      } else {
        for (final variant in productVariants) {
          totalVal += variant.quantity * variant.purchasePrice;
        }
      }
      if (p.quantity <= p.minStock) {
        lowStockCount++;
      }
    }

    return StockSummaryData(
      totalItems: products.length,
      totalValue: roundMoney(totalVal),
      lowStockItems: lowStockCount,
    );
  }
}
