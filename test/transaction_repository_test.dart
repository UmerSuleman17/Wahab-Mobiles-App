import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/transaction_repository.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late TransactionRepository repository;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = TransactionRepository(database);
  });

  tearDown(() async => database.close());

  Future<void> addProduct(String id) async {
    final now = DateTime(2026, 10, 25, 10);
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: id,
            name: 'Product $id',
            purchasePrice: 4,
            sellingPrice: 10,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> addSale({
    required String id,
    required String productId,
    required PaymentStatus status,
    required DateTime at,
    double total = 100,
  }) async {
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: id,
            total: total,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: status.index,
            saleType: SaleType.cash.index,
            createdAt: at,
          ),
        );
    await database.into(database.saleItems).insert(
          SaleItemsCompanion.insert(
            id: 'item-$id',
            saleId: id,
            productId: productId,
            quantity: 1,
            unitPrice: total,
            total: total,
          ),
        );
  }

  Future<void> addPurchase({
    required String id,
    required String productId,
    required DateTime at,
  }) async {
    final supplier = await (database.select(database.suppliers)
          ..where((row) => row.id.equals('supplier-1')))
        .getSingleOrNull();
    if (supplier == null) {
      await database.into(database.suppliers).insert(
            SuppliersCompanion.insert(
              id: 'supplier-1',
              name: 'Test supplier',
              createdAt: at,
            ),
          );
    }
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: id,
            supplierId: 'supplier-1',
            total: 100,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.paid.index,
            createdAt: at,
          ),
        );
    await database.into(database.purchaseItems).insert(
          PurchaseItemsCompanion.insert(
            id: 'item-$id',
            purchaseId: id,
            productId: productId,
            quantity: 1,
            unitPrice: 100,
            total: 100,
          ),
        );
  }

  Future<void> addCashEntry({
    required String id,
    required CashEntryType type,
    required double amount,
    required DateTime at,
    String? referenceId,
  }) {
    return database.into(database.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: id,
            type: type.index,
            amount: amount,
            description: id,
            referenceId: Value(referenceId),
            createdAt: at,
          ),
        );
  }

  Future<void> addStockEntry({
    required String id,
    required String productId,
    required DateTime at,
    String? referenceId,
  }) {
    return database.into(database.stockTransactions).insert(
          StockTransactionsCompanion.insert(
            id: id,
            productId: productId,
            type: StockTransactionType.adjustment.index,
            quantity: 1,
            unitPrice: 4,
            total: 4,
            referenceId: Value(referenceId),
            createdAt: at,
          ),
        );
  }

  test('product filter matches sale line items and includes stock movements',
      () async {
    final at = DateTime(2026, 10, 25, 12);
    await addProduct('product-1');
    await addProduct('product-2');
    await addSale(
      id: 'sale-0001',
      productId: 'product-1',
      status: PaymentStatus.paid,
      at: at,
    );
    await addSale(
      id: 'sale-0002',
      productId: 'product-2',
      status: PaymentStatus.pending,
      at: at,
    );
    await addPurchase(id: 'purchase-01', productId: 'product-1', at: at);
    await addPurchase(id: 'purchase-02', productId: 'product-2', at: at);
    await addStockEntry(id: 'stock-0001', productId: 'product-1', at: at);

    final records = await repository.getAll(
      const TransactionFilter(productId: 'product-1'),
    );

    expect(records.map((record) => record.id).toSet(), {
      'sale-0001',
      'purchase-01',
      'stock-0001',
    });
    expect(
      records.singleWhere((record) => record.id == 'sale-0001').productIds,
      ['product-1'],
    );
    expect(
      records.singleWhere((record) => record.id == 'purchase-01').productIds,
      ['product-1'],
    );
  });

  test('cash history keeps opening balance and hides linked reversal rows',
      () async {
    final at = DateTime(2026, 10, 25, 12);
    await addProduct('product-1');
    await addSale(
      id: 'sale-0001',
      productId: 'product-1',
      status: PaymentStatus.paid,
      at: at,
    );
    await addCashEntry(
      id: 'cash-adjustment',
      type: CashEntryType.cashDeposit,
      amount: 25,
      at: at,
    );
    await addCashEntry(
      id: 'opening-balance',
      type: CashEntryType.openingBalance,
      amount: 100,
      at: at,
      referenceId: 'business-1',
    );
    await addCashEntry(
      id: 'linked-reversal',
      type: CashEntryType.adjustment,
      amount: -5,
      at: at,
      referenceId: 'sale-0001',
    );
    await addCashEntry(
      id: 'sale-cash-duplicate',
      type: CashEntryType.cashSale,
      amount: 100,
      at: at,
      referenceId: 'sale-0001',
    );
    await addStockEntry(id: 'stock-standalone', productId: 'product-1', at: at);
    await addStockEntry(
      id: 'sale-stock-duplicate',
      productId: 'product-1',
      at: at,
      referenceId: 'sale-0001',
    );

    final records = await repository.getAll(
      TransactionFilter(
        types: const {
          TransactionType.cashAdjustment,
          TransactionType.stockAdjustment,
        },
        start: at,
        end: at,
      ),
    );

    expect(records.map((record) => record.id).toSet(), {
      'cash-adjustment',
      'opening-balance',
      'stock-standalone',
    });
  });

  test('status filter selects only transactions with that payment status',
      () async {
    final at = DateTime(2026, 10, 25, 12);
    await addProduct('product-1');
    await addSale(
      id: 'sale-paid-1',
      productId: 'product-1',
      status: PaymentStatus.paid,
      at: at,
    );
    await addSale(
      id: 'sale-pending-1',
      productId: 'product-1',
      status: PaymentStatus.pending,
      at: at,
    );

    final records = await repository.getAll(
      const TransactionFilter(status: PaymentStatus.pending),
    );

    expect(records.map((record) => record.id), ['sale-pending-1']);
  });

  test('text and inclusive amount bounds filter transaction history', () async {
    final at = DateTime(2026, 10, 25, 12);
    await addProduct('product-1');
    await addSale(
      id: 'sale-below',
      productId: 'product-1',
      status: PaymentStatus.paid,
      at: at,
      total: 99,
    );
    await addSale(
      id: 'sale-at-minimum',
      productId: 'product-1',
      status: PaymentStatus.paid,
      at: at,
      total: 100,
    );
    await addSale(
      id: 'sale-at-maximum',
      productId: 'product-1',
      status: PaymentStatus.paid,
      at: at,
      total: 200,
    );
    await addSale(
      id: 'sale-above',
      productId: 'product-1',
      status: PaymentStatus.paid,
      at: at,
      total: 201,
    );

    final records = await repository.getAll(
      const TransactionFilter(
        types: {TransactionType.sale},
        minAmount: 100,
        maxAmount: 200,
        query: 'SALE',
      ),
    );

    expect(records.map((record) => record.id).toSet(), {
      'sale-at-minimum',
      'sale-at-maximum',
    });
  });
}
