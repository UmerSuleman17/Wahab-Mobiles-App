import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/services/product_service.dart';
import 'package:wm_app/services/receipt_service.dart';
import 'package:wm_app/services/sale_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late Directory temporaryDirectory;
  late File databaseFile;
  late AppDatabase database;

  setUp(() async {
    temporaryDirectory =
        await Directory.systemTemp.createTemp('wm-offline-persistence-');
    databaseFile = File('${temporaryDirectory.path}/business.db');
    database = AppDatabase(NativeDatabase(databaseFile));
  });

  tearDown(() async {
    await database.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('cash sale history persists and remains writable after database reopen',
      () async {
    await ProductService(database).create(
      ProductsCompanion.insert(
        id: 'persisted-product',
        name: 'Persistent Phone',
        purchasePrice: 100,
        sellingPrice: 150,
        quantity: const Value(4),
        createdAt: DateTime(2026, 10, 27),
        updatedAt: DateTime(2026, 10, 27),
      ),
    );

    final firstSaleId = await SaleService(database).createCashSale(
      const [
        LineItemInput(
          productId: 'persisted-product',
          quantity: 2,
          unitPrice: 150,
        ),
      ],
      PaymentMethod.cash,
      discount: 20,
    );

    await database.close();
    database = AppDatabase(NativeDatabase(databaseFile));

    final firstSale = await (database.select(database.sales)
          ..where((row) => row.id.equals(firstSaleId)))
        .getSingle();
    final firstReceipt =
        await ReceiptService(database).getReceiptData(firstSale.receiptId!);
    final productAfterRestart = await (database.select(database.products)
          ..where((row) => row.id.equals('persisted-product')))
        .getSingle();
    final variantAfterRestart = await (database.select(database.productVariants)
          ..where((row) => row.id.equals('default:persisted-product')))
        .getSingle();

    expect(productAfterRestart.quantity, 2);
    expect(variantAfterRestart.quantity, 2);
    expect(firstSale.total, 280);
    expect(firstReceipt?.total, 280);
    expect(firstReceipt?.items.single.variant?.id, 'default:persisted-product');
    expect(firstReceipt?.items.single.total, 300);
    expect(await database.select(database.cashEntries).get(), hasLength(1));
    expect(
        await database.select(database.stockTransactions).get(), hasLength(2));

    final secondSaleId = await SaleService(database).createCashSale(
      const [
        LineItemInput(
          productId: 'persisted-product',
          variantId: 'default:persisted-product',
          quantity: 1,
          unitPrice: 150,
        ),
      ],
      PaymentMethod.cash,
    );

    final productAfterSecondSale = await (database.select(database.products)
          ..where((row) => row.id.equals('persisted-product')))
        .getSingle();
    final cashEntries = await database.select(database.cashEntries).get();
    final stockMovements =
        await database.select(database.stockTransactions).get();

    expect(secondSaleId, isNot(firstSaleId));
    expect(productAfterSecondSale.quantity, 1);
    expect(
        cashEntries.map((entry) => entry.amount).reduce((a, b) => a + b), 430);
    expect(
        stockMovements
            .map((movement) => movement.quantity)
            .reduce((a, b) => a + b),
        1);
    expect(await database.select(database.sales).get(), hasLength(2));
    expect(await database.select(database.receipts).get(), hasLength(2));
  });
}
