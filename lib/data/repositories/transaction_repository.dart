import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/models/models.dart';

class TransactionRepository {
  TransactionRepository(this._db);

  final AppDatabase _db;

  Future<List<TransactionRecord>> getAll(TransactionFilter filter) async {
    final records = <TransactionRecord>[];

    final shouldIncludeSale =
        filter.types.isEmpty || filter.types.contains(TransactionType.sale);
    final shouldIncludePurchase =
        filter.types.isEmpty || filter.types.contains(TransactionType.purchase);
    final shouldIncludeExpense =
        filter.types.isEmpty || filter.types.contains(TransactionType.expense);
    final shouldIncludeSupplierPayment = filter.types.isEmpty ||
        filter.types.contains(TransactionType.supplierPayment);
    final shouldIncludeCustomerPayment = filter.types.isEmpty ||
        filter.types.contains(TransactionType.customerPayment);
    final shouldIncludeCashAdjustment = filter.types.isEmpty ||
        filter.types.contains(TransactionType.cashAdjustment);
    final shouldIncludeStockAdjustment = filter.types.isEmpty ||
        filter.types.contains(TransactionType.stockAdjustment);

    // 1. Sales
    if (shouldIncludeSale && filter.supplierId == null) {
      var query = _db.select(_db.sales);
      if (filter.start != null && filter.end != null) {
        query.where(
            (t) => t.createdAt.isBetweenValues(filter.start!, filter.end!));
      } else if (filter.start != null) {
        query.where((t) => t.createdAt.isBiggerOrEqualValue(filter.start!));
      } else if (filter.end != null) {
        query.where((t) => t.createdAt.isSmallerOrEqualValue(filter.end!));
      }
      if (filter.customerId != null) {
        query.where((t) => t.customerId.equals(filter.customerId!));
      }
      if (filter.status != null) {
        query.where((t) => t.paymentStatus.equals(filter.status!.index));
      }
      final sales = await query.get();
      final saleProducts = <String, List<String>>{};
      if (sales.isNotEmpty) {
        final items = await (_db.select(_db.saleItems)
              ..where((t) => t.saleId.isIn(sales.map((sale) => sale.id))))
            .get();
        for (final item in items) {
          saleProducts.putIfAbsent(item.saleId, () => []).add(item.productId);
        }
      }
      for (final s in sales) {
        records.add(TransactionRecord(
          id: s.id,
          type: TransactionType.sale,
          title: 'Sale #${s.receiptId ?? s.id.substring(0, 8)}',
          subtitle: s.notes,
          amount: s.total,
          date: s.createdAt,
          paymentMethod:
              s.saleType != SaleType.credit.index && s.amountReceived > 0
                  ? PaymentMethod.values[s.paymentMethod]
                  : null,
          isVoided: s.isVoided,
          customerId: s.customerId,
          status: PaymentStatus.values[s.paymentStatus],
          productIds: saleProducts[s.id] ?? const [],
        ));
      }
    }

    // 2. Purchases
    if (shouldIncludePurchase && filter.customerId == null) {
      var query = _db.select(_db.purchases);
      if (filter.start != null && filter.end != null) {
        query.where(
            (t) => t.createdAt.isBetweenValues(filter.start!, filter.end!));
      } else if (filter.start != null) {
        query.where((t) => t.createdAt.isBiggerOrEqualValue(filter.start!));
      } else if (filter.end != null) {
        query.where((t) => t.createdAt.isSmallerOrEqualValue(filter.end!));
      }
      if (filter.supplierId != null) {
        query.where((t) => t.supplierId.equals(filter.supplierId!));
      }
      if (filter.status != null) {
        query.where((t) => t.paymentStatus.equals(filter.status!.index));
      }
      final purchases = await query.get();
      final purchaseProducts = <String, List<String>>{};
      if (purchases.isNotEmpty) {
        final items = await (_db.select(_db.purchaseItems)
              ..where((t) => t.purchaseId.isIn(
                    purchases.map((purchase) => purchase.id),
                  )))
            .get();
        for (final item in items) {
          purchaseProducts
              .putIfAbsent(item.purchaseId, () => [])
              .add(item.productId);
        }
      }
      for (final p in purchases) {
        records.add(TransactionRecord(
          id: p.id,
          type: TransactionType.purchase,
          title: 'Purchase #${p.receiptId ?? p.id.substring(0, 8)}',
          subtitle: p.notes,
          amount: p.total,
          date: p.createdAt,
          paymentMethod:
              p.amountPaid > 0 ? PaymentMethod.values[p.paymentMethod] : null,
          isVoided: p.isVoided,
          supplierId: p.supplierId,
          status: PaymentStatus.values[p.paymentStatus],
          productIds: purchaseProducts[p.id] ?? const [],
        ));
      }
    }

    // 3. Expenses
    if (shouldIncludeExpense &&
        filter.customerId == null &&
        filter.supplierId == null) {
      var query = _db.select(_db.expenses);
      if (filter.start != null && filter.end != null) {
        query.where(
            (t) => t.createdAt.isBetweenValues(filter.start!, filter.end!));
      } else if (filter.start != null) {
        query.where((t) => t.createdAt.isBiggerOrEqualValue(filter.start!));
      } else if (filter.end != null) {
        query.where((t) => t.createdAt.isSmallerOrEqualValue(filter.end!));
      }
      final expenses = await query.get();
      for (final e in expenses) {
        records.add(TransactionRecord(
          id: e.id,
          type: TransactionType.expense,
          title: e.description.isNotEmpty ? e.description : 'Expense',
          subtitle: e.reference,
          amount: e.amount,
          date: e.createdAt,
          paymentMethod: PaymentMethod.values[e.paymentMethod],
          isVoided: e.isVoided,
        ));
      }
    }

    // 4. Supplier Payments
    if (shouldIncludeSupplierPayment && filter.customerId == null) {
      var query = _db.select(_db.supplierPayments);
      if (filter.start != null && filter.end != null) {
        query.where(
            (t) => t.createdAt.isBetweenValues(filter.start!, filter.end!));
      } else if (filter.start != null) {
        query.where((t) => t.createdAt.isBiggerOrEqualValue(filter.start!));
      } else if (filter.end != null) {
        query.where((t) => t.createdAt.isSmallerOrEqualValue(filter.end!));
      }
      if (filter.supplierId != null) {
        query.where((t) => t.supplierId.equals(filter.supplierId!));
      }
      final sp = await query.get();
      for (final p in sp) {
        records.add(TransactionRecord(
          id: p.id,
          type: TransactionType.supplierPayment,
          title: 'Supplier Payment',
          subtitle: p.notes ?? p.reference,
          amount: p.amount,
          date: p.createdAt,
          paymentMethod: PaymentMethod.values[p.paymentMethod],
          isVoided: p.isVoided,
          supplierId: p.supplierId,
        ));
      }
    }

    // 5. Customer Payments
    if (shouldIncludeCustomerPayment && filter.supplierId == null) {
      var query = _db.select(_db.customerPayments);
      if (filter.start != null && filter.end != null) {
        query.where(
            (t) => t.createdAt.isBetweenValues(filter.start!, filter.end!));
      } else if (filter.start != null) {
        query.where((t) => t.createdAt.isBiggerOrEqualValue(filter.start!));
      } else if (filter.end != null) {
        query.where((t) => t.createdAt.isSmallerOrEqualValue(filter.end!));
      }
      if (filter.customerId != null) {
        query.where((t) => t.customerId.equals(filter.customerId!));
      }
      final cp = await query.get();
      for (final p in cp) {
        records.add(TransactionRecord(
          id: p.id,
          type: TransactionType.customerPayment,
          title: 'Customer Payment',
          subtitle: p.notes ?? p.reference,
          amount: p.amount,
          date: p.createdAt,
          paymentMethod: PaymentMethod.values[p.paymentMethod],
          isVoided: p.isVoided,
          customerId: p.customerId,
        ));
      }
    }

    // Cash entries already represented by a sale, purchase, payment, or
    // expense stay on that business record; only standalone cash activity is
    // surfaced here to avoid duplicate history rows.
    if (shouldIncludeCashAdjustment &&
        filter.customerId == null &&
        filter.supplierId == null) {
      final standaloneCashTypes = [
        CashEntryType.cashWithdrawal.index,
        CashEntryType.cashDeposit.index,
        CashEntryType.otherIncome.index,
        CashEntryType.otherExpense.index,
        CashEntryType.adjustment.index,
        CashEntryType.openingBalance.index,
      ];
      var query = _db.select(_db.cashEntries)
        ..where((t) =>
            t.type.isIn(standaloneCashTypes) &
            (t.referenceId.isNull() |
                t.type.equals(CashEntryType.openingBalance.index)));
      if (filter.start != null && filter.end != null) {
        query.where(
          (t) => t.createdAt.isBetweenValues(filter.start!, filter.end!),
        );
      } else if (filter.start != null) {
        query.where((t) => t.createdAt.isBiggerOrEqualValue(filter.start!));
      } else if (filter.end != null) {
        query.where((t) => t.createdAt.isSmallerOrEqualValue(filter.end!));
      }
      final entries = await query.get();
      for (final entry in entries) {
        final type = CashEntryType.values[entry.type];
        final title = switch (type) {
          CashEntryType.cashWithdrawal => 'Cash withdrawal',
          CashEntryType.cashDeposit => 'Cash deposit',
          CashEntryType.otherIncome => 'Other income',
          CashEntryType.otherExpense => 'Other expense',
          CashEntryType.openingBalance => 'Opening cash balance',
          CashEntryType.adjustment => 'Cash adjustment',
          _ => 'Cash adjustment',
        };
        records.add(TransactionRecord(
          id: entry.id,
          type: TransactionType.cashAdjustment,
          title: title,
          subtitle: entry.description,
          amount: entry.amount.abs(),
          date: entry.createdAt,
        ));
      }
    }

    // Stock movements attached to a sale or purchase are already represented
    // by that transaction. Keep only unlinked inventory history rows here.
    if (shouldIncludeStockAdjustment &&
        filter.customerId == null &&
        filter.supplierId == null) {
      var query = _db.select(_db.stockTransactions)
        ..where((t) => t.referenceId.isNull());
      if (filter.productId != null) {
        query.where((t) => t.productId.equals(filter.productId!));
      }
      if (filter.start != null && filter.end != null) {
        query.where(
          (t) => t.createdAt.isBetweenValues(filter.start!, filter.end!),
        );
      } else if (filter.start != null) {
        query.where((t) => t.createdAt.isBiggerOrEqualValue(filter.start!));
      } else if (filter.end != null) {
        query.where((t) => t.createdAt.isSmallerOrEqualValue(filter.end!));
      }
      final movements = await query.get();
      for (final movement in movements) {
        final movementType = StockTransactionType.values[movement.type];
        final title = switch (movementType) {
          StockTransactionType.stockIn => 'Stock received',
          StockTransactionType.stockOut => 'Stock removed',
          StockTransactionType.adjustment => 'Stock adjustment',
          StockTransactionType.saleReturn => 'Sale return',
          StockTransactionType.purchaseReturn => 'Purchase return',
        };
        records.add(TransactionRecord(
          id: movement.id,
          type: TransactionType.stockAdjustment,
          title: title,
          subtitle: movement.reason,
          amount: movement.total.abs(),
          date: movement.createdAt,
          productIds: [movement.productId],
        ));
      }
    }

    // Post-query filtering
    var filtered = records;
    if (filter.paymentMethod != null) {
      filtered = filtered
          .where((r) => r.paymentMethod == filter.paymentMethod)
          .toList();
    }
    if (filter.minAmount != null) {
      filtered = filtered.where((r) => r.amount >= filter.minAmount!).toList();
    }
    if (filter.maxAmount != null) {
      filtered = filtered.where((r) => r.amount <= filter.maxAmount!).toList();
    }
    if (filter.productId != null) {
      filtered = filtered
          .where((r) => r.productIds.contains(filter.productId))
          .toList();
    }
    if (filter.status != null) {
      filtered = filtered.where((r) => r.status == filter.status).toList();
    }
    if (filter.query.isNotEmpty) {
      final q = filter.query.toLowerCase();
      filtered = filtered
          .where((r) =>
              r.title.toLowerCase().contains(q) ||
              (r.subtitle != null && r.subtitle!.toLowerCase().contains(q)))
          .toList();
    }

    // Sort descending by date
    filtered.sort((a, b) => b.date.compareTo(a.date));
    return filtered;
  }
}
