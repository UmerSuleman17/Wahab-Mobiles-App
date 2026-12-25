import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/cash/providers/cash_providers.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';
import 'package:wm_app/services/report_service.dart';

class DashboardSummary {
  const DashboardSummary({
    required this.salesToday,
    required this.expensesToday,
    required this.expectedCash,
    this.openingCash = 0,
    this.cashIncoming = 0,
    this.cashOutgoing = 0,
    this.actualCash,
    this.cashDifference,
    required this.supplierDue,
    this.totalReceivables = 0,
    this.dueTodayReceivables = 0,
    this.overdueReceivables = 0,
    this.customersWithReceivables = 0,
    required this.productCount,
    required this.unitsOnHand,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.recentActivity,
  });

  final SalesReportData salesToday;
  final ExpenseReportData expensesToday;
  final double expectedCash;
  final double openingCash;
  final double cashIncoming;
  final double cashOutgoing;
  final double? actualCash;
  final double? cashDifference;
  final double supplierDue;
  final double totalReceivables;
  final double dueTodayReceivables;
  final double overdueReceivables;
  final int customersWithReceivables;
  final int productCount;
  final double unitsOnHand;
  final int lowStockCount;
  final int outOfStockCount;
  final List<TransactionRecord> recentActivity;
}

final dashboardSummaryProvider = FutureProvider<DashboardSummary>((ref) async {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day);
  final end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
  final reports = ref.watch(reportServiceProvider);

  final results = await Future.wait<Object>([
    reports.getSalesReport(start, end),
    reports.getExpenseReport(start, end),
    reports.getSupplierBalances(),
    ref.watch(dailyCashSummaryProvider(start).future),
    ref.watch(productListProvider.future),
    ref.watch(transactionHistoryProvider.future),
    reports.getReceivableSales(),
  ]);

  final sales = results[0] as SalesReportData;
  final expenses = results[1] as ExpenseReportData;
  final suppliers = results[2] as List<SupplierBalanceData>;
  final cash = results[3] as DailyCashSummary;
  final products = results[4] as List<Product>;
  final activity = results[5] as List<TransactionRecord>;
  final receivables = results[6] as List<ReceivableSaleData>;
  final openReceivables = receivables.where((row) => row.remaining > 0.009);

  return DashboardSummary(
    salesToday: sales,
    expensesToday: expenses,
    expectedCash: cash.expectedClosing,
    openingCash: cash.openingBalance,
    cashIncoming: roundMoney(cash.totalIncoming - cash.openingBalance),
    cashOutgoing: cash.totalOutgoing,
    actualCash: cash.closing?.actualClosing,
    cashDifference: cash.closing?.difference,
    supplierDue: suppliers.fold(0, (sum, supplier) => sum + supplier.balance),
    totalReceivables: roundMoney(
      openReceivables.fold<double>(0, (sum, row) => sum + row.remaining),
    ),
    dueTodayReceivables: roundMoney(
      openReceivables
          .where((row) => row.status == ReceivableStatus.dueToday)
          .fold<double>(0, (sum, row) => sum + row.remaining),
    ),
    overdueReceivables: roundMoney(
      openReceivables
          .where((row) => row.status == ReceivableStatus.overdue)
          .fold<double>(0, (sum, row) => sum + row.remaining),
    ),
    customersWithReceivables: openReceivables
        .map((row) => row.sale.customerId)
        .whereType<String>()
        .toSet()
        .length,
    productCount: products.length,
    unitsOnHand: products.fold(0, (sum, product) => sum + product.quantity),
    lowStockCount: products
        .where((product) =>
            product.quantity > 0 && product.quantity <= product.minStock)
        .length,
    outOfStockCount: products.where((product) => product.quantity <= 0).length,
    recentActivity: activity.take(5).toList(growable: false),
  );
});
