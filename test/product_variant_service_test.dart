import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/product_variant_repository.dart';
import 'package:wm_app/services/product_service.dart';
import 'package:wm_app/services/product_variant_service.dart';
import 'package:wm_app/services/inventory_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late ProductVariantService variants;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    variants = ProductVariantService(database);
    await ProductService(database).create(
      ProductsCompanion.insert(
        id: 'product-1',
        name: 'Galaxy A55',
        productType: const drift.Value('mobile_phone'),
        brand: const drift.Value('Samsung'),
        model: const drift.Value('A55'),
        sku: const drift.Value('BASE-SKU'),
        barcode: const drift.Value('BASE-BAR'),
        purchasePrice: 100,
        sellingPrice: 140,
        quantity: const drift.Value(5),
        createdAt: DateTime(2026, 10, 27),
        updatedAt: DateTime(2026, 10, 27),
      ),
    );
  });

  tearDown(() => database.close());

  ProductVariantInput input({
    String? ram = '8 GB',
    String? storage = '256 GB',
    String? color = 'Blue',
    String? sku = 'BLUE-8-256',
    String? barcode = 'VARIANT-BAR',
    double purchasePrice = 110,
    double sellingPrice = 150,
    int minStock = 2,
  }) =>
      ProductVariantInput(
        ram: ram,
        storage: storage,
        color: color,
        sku: sku,
        barcode: barcode,
        purchasePrice: purchasePrice,
        sellingPrice: sellingPrice,
        minStock: minStock,
      );

  test('creates a variant and records opening stock in the ledger', () async {
    final id = await variants.create(
      productId: 'product-1',
      input: input(),
      openingQuantity: 2,
    );

    final created = await (database.select(database.productVariants)
          ..where((row) => row.id.equals(id)))
        .getSingle();
    final product = await database.select(database.products).getSingle();
    final movement = await (database.select(database.stockTransactions)
          ..where((row) => row.variantId.equals(id)))
        .getSingle();
    expect(created.isDefault, isFalse);
    expect(created.quantity, 2);
    expect(product.quantity, 7);
    expect(movement.variantId, id);
    expect(movement.quantity, 2);
    expect(movement.type, StockTransactionType.adjustment.index);
  });

  test('loads a product variant list including its default row', () async {
    final rows = await variants.getByProduct('product-1');

    expect(rows, hasLength(1));
    expect(rows.single.isDefault, isTrue);
  });

  test('rejects invalid values and indistinguishable variants', () async {
    for (final badInput in [
      input(purchasePrice: -1),
      input(sellingPrice: double.nan),
      input(ram: null, storage: null, color: ' ', sku: null, barcode: null),
    ]) {
      await expectLater(
        variants.create(productId: 'product-1', input: badInput),
        throwsA(isA<ValidationException>()),
      );
    }
    await expectLater(
      variants.create(
        productId: 'product-1',
        input: input(),
        openingQuantity: double.infinity,
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(await database.select(database.productVariants).get(), hasLength(1));
    expect(
        await database.select(database.stockTransactions).get(), hasLength(1));
  });

  test('used variant can update price without changing identity or stock',
      () async {
    final id = await variants.create(
      productId: 'product-1',
      input: input(),
      openingQuantity: 3,
    );
    await variants.update(
      productId: 'product-1',
      variantId: id,
      input: input(sellingPrice: 155, minStock: 3),
    );

    final updated = await (database.select(database.productVariants)
          ..where((row) => row.id.equals(id)))
        .getSingle();
    expect(updated.color, 'Blue');
    expect(updated.sellingPrice, 155);
    expect(updated.minStock, 3);
    expect(updated.quantity, 3);
    expect((await database.select(database.products).getSingle()).quantity, 8);
    expect(
        await database.select(database.stockTransactions).get(), hasLength(2));
  });

  test('product edit cannot change default variant identity after history',
      () async {
    await expectLater(
      ProductService(database).update(
        'product-1',
        const ProductsCompanion(
          color: drift.Value('Graphite'),
          sku: drift.Value('BASE-SKU-UPDATED'),
        ),
      ),
      throwsA(isA<ValidationException>()),
    );

    final product = await database.select(database.products).getSingle();
    expect(product.color, isNull);
    expect(product.sku, 'BASE-SKU');

    await ProductService(database).update(
      'product-1',
      const ProductsCompanion(sellingPrice: drift.Value(155)),
    );
    expect(
      (await database.select(database.products).getSingle()).sellingPrice,
      155,
    );
  });

  test('a non-default variant cannot be edited into an unidentified row',
      () async {
    final id = await variants.create(
      productId: 'product-1',
      input: input(),
    );

    await expectLater(
      variants.update(
        productId: 'product-1',
        variantId: id,
        input: input(
          ram: null,
          storage: null,
          color: ' ',
          sku: null,
          barcode: null,
        ),
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      (await (database.select(database.productVariants)
                ..where((row) => row.id.equals(id)))
              .getSingle())
          .color,
      'Blue',
    );
  });

  test('unused variant identity can be corrected before history exists',
      () async {
    final id = await variants.create(
      productId: 'product-1',
      input: input(),
    );

    await variants.update(
      productId: 'product-1',
      variantId: id,
      input: input(color: 'Navy', sku: 'NAVY-8-256'),
    );

    final updated = await (database.select(database.productVariants)
          ..where((row) => row.id.equals(id)))
        .getSingle();
    expect(updated.color, 'Navy');
    expect(updated.sku, 'NAVY-8-256');
  });

  test(
      'editing default variant prices mirrors catalog while preserving identity',
      () async {
    await variants.update(
      productId: 'product-1',
      variantId: ProductVariantRepository.defaultId('product-1'),
      input: input(
        ram: null,
        storage: null,
        color: null,
        sku: 'BASE-SKU',
        barcode: 'BASE-BAR',
        purchasePrice: 120,
        sellingPrice: 160,
      ),
    );

    final product = await database.select(database.products).getSingle();
    expect(product.ram, isNull);
    expect(product.storage, isNull);
    expect(product.color, isNull);
    expect(product.sku, 'BASE-SKU');
    expect(product.barcode, 'BASE-BAR');
    expect(product.purchasePrice, 120);
    expect(product.sellingPrice, 160);
    expect(product.quantity, 5);
  });

  test('SKU and barcode remain unique across products and variants', () async {
    final otherId = await variants.create(
      productId: 'product-1',
      input: input(),
    );
    await expectLater(
      variants.create(
        productId: 'product-1',
        input: input(color: 'Red', sku: 'blue-8-256'),
      ),
      throwsA(isA<DuplicateRecordException>()),
    );
    await expectLater(
      variants.update(
        productId: 'product-1',
        variantId: otherId,
        input: input(barcode: 'base-bar'),
      ),
      throwsA(isA<DuplicateRecordException>()),
    );
    await ProductService(database).create(
      ProductsCompanion.insert(
        id: 'product-2',
        name: 'Second product',
        sku: const drift.Value('OTHER-SKU'),
        purchasePrice: 1,
        sellingPrice: 2,
        createdAt: DateTime(2026, 10, 27),
        updatedAt: DateTime(2026, 10, 27),
      ),
    );
    await expectLater(
      ProductService(database).update(
        'product-2',
        const ProductsCompanion(sku: drift.Value('blue-8-256')),
      ),
      throwsA(isA<DuplicateRecordException>()),
    );
    expect(
      (await (database.select(database.products)
                ..where((row) => row.id.equals('product-1')))
              .getSingle())
          .sku,
      'BASE-SKU',
    );
  });

  test('General Product variants can use SKU without phone-only specs',
      () async {
    await ProductService(database).create(
      ProductsCompanion.insert(
        id: 'general-product',
        name: 'Protective Case',
        purchasePrice: 100,
        sellingPrice: 200,
        createdAt: DateTime(2026, 10, 27),
        updatedAt: DateTime(2026, 10, 27),
      ),
    );
    final id = await variants.create(
      productId: 'general-product',
      input: input(
        ram: null,
        storage: null,
        color: null,
        sku: 'CASE-BLACK',
        barcode: null,
      ),
    );

    final created = await (database.select(database.productVariants)
          ..where((row) => row.id.equals(id)))
        .getSingle();
    expect(created.sku, 'CASE-BLACK');
    expect(created.ram, isNull);
    expect(created.storage, isNull);
    expect(created.color, isNull);
  });

  test('only unused non-default variants can be removed', () async {
    final defaultId = ProductVariantRepository.defaultId('product-1');
    await expectLater(
      variants.remove(productId: 'product-1', variantId: defaultId),
      throwsA(isA<ValidationException>()),
    );

    final unusedId = await variants.create(
      productId: 'product-1',
      input: input(color: 'Green', sku: 'GREEN-8-256', barcode: 'GREEN-BAR'),
    );
    await variants.remove(productId: 'product-1', variantId: unusedId);
    expect(
      await (database.select(database.productVariants)
            ..where((row) => row.id.equals(unusedId)))
          .getSingleOrNull(),
      isNull,
    );

    final usedId = await variants.create(
      productId: 'product-1',
      input: input(color: 'Black', sku: 'BLACK-8-256', barcode: 'BLACK-BAR'),
      openingQuantity: 1,
    );
    await expectLater(
      variants.remove(productId: 'product-1', variantId: usedId),
      throwsA(isA<ValidationException>()),
    );
    expect(
      await (database.select(database.productVariants)
            ..where((row) => row.id.equals(usedId)))
          .getSingleOrNull(),
      isNotNull,
    );

    final drainedId = await variants.create(
      productId: 'product-1',
      input: input(color: 'Silver', sku: 'SILVER-8-256', barcode: 'SILVER-BAR'),
      openingQuantity: 1,
    );
    await InventoryService(database).moveStock(
      productId: 'product-1',
      variantId: drainedId,
      delta: -1,
      type: StockTransactionType.stockOut,
      unitPrice: 150,
    );
    expect(
      (await (database.select(database.productVariants)
                ..where((row) => row.id.equals(drainedId)))
              .getSingle())
          .quantity,
      0,
    );
    await expectLater(
      variants.remove(productId: 'product-1', variantId: drainedId),
      throwsA(isA<ValidationException>()),
    );
    expect(
      await database.select(database.stockTransactions).get(),
      hasLength(4),
    );
  });
}
