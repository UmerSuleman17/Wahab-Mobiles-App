import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/repositories/purchase_repository.dart';
import 'package:wm_app/data/repositories/sale_repository.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  final createdAt = DateTime(2026, 10, 27);

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'product-1',
            name: 'Galaxy A55',
            purchasePrice: 100,
            sellingPrice: 150,
            quantity: const Value(2),
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'variant-navy',
            productId: 'product-1',
            ram: const Value('8 GB'),
            storage: const Value('256 GB'),
            color: const Value('Navy'),
            sku: const Value('A55-8-256-NAVY'),
            purchasePrice: 100,
            sellingPrice: 150,
            quantity: const Value(2),
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
    await database.into(database.suppliers).insert(
          SuppliersCompanion.insert(
            id: 'supplier-1',
            name: 'Phone Supplier',
            createdAt: createdAt,
          ),
        );
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: 'sale-1',
            total: 150,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.paid.index,
            saleType: SaleType.cash.index,
            amountReceived: const Value(150),
            createdAt: createdAt,
          ),
        );
    await database.into(database.saleItems).insert(
          SaleItemsCompanion.insert(
            id: 'sale-line-1',
            saleId: 'sale-1',
            productId: 'product-1',
            variantId: const Value('variant-navy'),
            quantity: 1,
            unitPrice: 150,
            total: 150,
          ),
        );
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: 'purchase-1',
            supplierId: 'supplier-1',
            total: 100,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.paid.index,
            amountPaid: const Value(100),
            createdAt: createdAt,
          ),
        );
    await database.into(database.purchaseItems).insert(
          PurchaseItemsCompanion.insert(
            id: 'purchase-line-1',
            purchaseId: 'purchase-1',
            productId: 'product-1',
            variantId: const Value('variant-navy'),
            quantity: 1,
            unitPrice: 100,
            total: 100,
          ),
        );
  });

  tearDown(() async => database.close());

  test('sale detail returns the exact linked product variant', () async {
    final detail = await SaleRepository(database).getSaleDetail('sale-1');

    expect(detail.items.single.variant?.id, 'variant-navy');
    expect(detail.items.single.variant?.color, 'Navy');
  });

  test('purchase detail returns the exact linked product variant', () async {
    final detail =
        await PurchaseRepository(database).getPurchaseDetail('purchase-1');

    expect(detail.items.single.variant?.id, 'variant-navy');
    expect(detail.items.single.variant?.color, 'Navy');
  });
}
