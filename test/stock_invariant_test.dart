import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/product_repository.dart';
import 'package:wm_app/services/inventory_service.dart';
import 'package:wm_app/services/product_service.dart';
import 'package:wm_app/services/stock_adjustment_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late InventoryService inventory;
  late ProductRepository products;
  late ProductService productService;
  late StockAdjustmentService adjustments;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    inventory = InventoryService(database);
    products = ProductRepository(database);
    productService = ProductService(database, products: products);
    adjustments = StockAdjustmentService(database);
  });

  tearDown(() async => database.close());

  Future<void> insertProduct({double quantity = 5}) async {
    final now = DateTime.now();
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'product-1',
            name: 'Test product',
            purchasePrice: 4,
            sellingPrice: 10,
            quantity: drift.Value(quantity),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<double> getQuantity() async =>
      (await (database.select(database.products)
                ..where((row) => row.id.equals('product-1')))
              .getSingle())
          .quantity;

  test('stock adjustment rejects non-finite and non-positive quantities',
      () async {
    await insertProduct();

    for (final quantity in [0.0, -1.0, double.nan, double.infinity]) {
      await expectLater(
        adjustments.adjustStock(
          'product-1',
          quantity,
          true,
          'Found stock',
        ),
        throwsA(isA<InvalidAmountException>()),
      );
    }

    expect(await getQuantity(), 5);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('stock adjustment records quantity, ledger, and audit together',
      () async {
    await insertProduct();

    await adjustments.adjustStock('product-1', 2.5, true, 'Found stock');

    expect(await getQuantity(), 7.5);
    final transaction =
        (await database.select(database.stockTransactions).get()).single;
    expect(transaction.quantity, 2.5);
    expect(transaction.type, StockTransactionType.adjustment.index);
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('variant movement updates only its stock and the product aggregate',
      () async {
    await insertProduct(quantity: 5);
    final now = DateTime.now();
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'variant-blue',
            productId: 'product-1',
            ram: const drift.Value('8 GB'),
            storage: const drift.Value('256 GB'),
            color: const drift.Value('Blue'),
            purchasePrice: 4,
            sellingPrice: 10,
            quantity: const drift.Value(7),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await inventory.moveStock(
      productId: 'product-1',
      variantId: 'variant-blue',
      delta: -2,
      type: StockTransactionType.stockOut,
      unitPrice: 4,
    );

    final variants = await (database.select(database.productVariants)
          ..where((row) => row.productId.equals('product-1')))
        .get();
    expect(
      variants.singleWhere((variant) => variant.isDefault).quantity,
      5,
    );
    expect(
      variants.singleWhere((variant) => variant.id == 'variant-blue').quantity,
      5,
    );
    expect(await getQuantity(), 10);
    expect(
      (await database.select(database.stockTransactions).getSingle()).variantId,
      'variant-blue',
    );
  });

  test('variant adjustment updates its stock, aggregate, ledger, and audit',
      () async {
    await insertProduct(quantity: 5);
    final now = DateTime.now();
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'variant-blue',
            productId: 'product-1',
            color: const drift.Value('Blue'),
            purchasePrice: 4,
            sellingPrice: 10,
            quantity: const drift.Value(7),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await adjustments.adjustStock(
      'product-1',
      2,
      false,
      'Damaged',
      variantId: 'variant-blue',
    );

    final variants = await (database.select(database.productVariants)
          ..where((row) => row.productId.equals('product-1')))
        .get();
    expect(
      variants.singleWhere((variant) => variant.isDefault).quantity,
      5,
    );
    expect(
      variants.singleWhere((variant) => variant.id == 'variant-blue').quantity,
      5,
    );
    expect(await getQuantity(), 10);
    final transaction =
        await database.select(database.stockTransactions).getSingle();
    expect(transaction.variantId, 'variant-blue');
    expect(transaction.quantity, -2);
    expect(transaction.reason, 'Damaged');
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('variant movement rejects a variant owned by another product', () async {
    await insertProduct(quantity: 5);
    final now = DateTime.now();
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'product-2',
            name: 'Other product',
            purchasePrice: 4,
            sellingPrice: 10,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'other-variant',
            productId: 'product-2',
            purchasePrice: 4,
            sellingPrice: 10,
            createdAt: now,
            updatedAt: now,
          ),
        );

    await expectLater(
      inventory.moveStock(
        productId: 'product-1',
        variantId: 'other-variant',
        delta: -1,
        type: StockTransactionType.stockOut,
        unitPrice: 4,
      ),
      throwsA(isA<ValidationException>()),
    );

    expect(await getQuantity(), 5);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
    expect(
      await (database.select(database.productVariants)
            ..where((row) => row.productId.equals('product-1')))
          .get(),
      isEmpty,
    );
  });

  test('insufficient stock adjustment rolls back quantity, history, and audit',
      () async {
    await insertProduct(quantity: 1);

    await expectLater(
      adjustments.adjustStock('product-1', 2, false, 'Damaged stock'),
      throwsA(isA<InsufficientStockException>()),
    );

    expect(await getQuantity(), 1);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('inventory service rejects invalid movement before writing', () async {
    await insertProduct();

    for (final delta in [0.0, double.nan, double.infinity]) {
      await expectLater(
        inventory.moveStock(
          productId: 'product-1',
          delta: delta,
          type: StockTransactionType.stockIn,
          unitPrice: 4,
        ),
        throwsA(isA<ValidationException>()),
      );
    }
    await expectLater(
      inventory.moveStock(
        productId: 'product-1',
        delta: -1,
        type: StockTransactionType.stockIn,
        unitPrice: 4,
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      inventory.moveStock(
        productId: 'product-1',
        delta: 1,
        type: StockTransactionType.stockIn,
        unitPrice: double.nan,
      ),
      throwsA(isA<ValidationException>()),
    );

    expect(await getQuantity(), 5);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
  });

  test('inventory service rolls back product update if ledger insert fails',
      () async {
    await insertProduct();
    await database.customStatement('''
      CREATE TRIGGER fail_stock_ledger
      BEFORE INSERT ON stock_transactions
      BEGIN
        SELECT RAISE(ABORT, 'injected stock ledger failure');
      END;
    ''');

    await expectLater(
      inventory.moveStock(
        productId: 'product-1',
        delta: 1,
        type: StockTransactionType.stockIn,
        unitPrice: 4,
      ),
      throwsA(anything),
    );

    expect(await getQuantity(), 5);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
  });

  ProductsCompanion productInput({
    required String id,
    double purchasePrice = 4,
    double sellingPrice = 10,
    double quantity = 0,
    String? sku,
    String? barcode,
  }) {
    return ProductsCompanion.insert(
      id: id,
      name: '  Test product  ',
      purchasePrice: purchasePrice,
      sellingPrice: sellingPrice,
      quantity: drift.Value(quantity),
      sku: drift.Value(sku),
      barcode: drift.Value(barcode),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  test('product create rejects invalid prices and quantities', () async {
    final invalid = [
      productInput(id: 'negative-purchase', purchasePrice: -1),
      productInput(id: 'nan-purchase', purchasePrice: double.nan),
      productInput(id: 'infinite-selling', sellingPrice: double.infinity),
      productInput(id: 'negative-selling', sellingPrice: -0.01),
      productInput(id: 'negative-quantity', quantity: -1),
      productInput(id: 'nan-quantity', quantity: double.nan),
      productInput(id: 'infinite-quantity', quantity: double.infinity),
    ];

    for (final product in invalid) {
      await expectLater(
        productService.create(product),
        throwsA(isA<ValidationException>()),
      );
    }

    expect(await database.select(database.products).get(), isEmpty);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
  });

  test('product create and quantity updates keep stock ledger in sync',
      () async {
    await productService.create(productInput(id: 'tracked', quantity: 2));
    expect((await products.getById('tracked')).quantity, 2);
    final defaultVariant = await (database.select(database.productVariants)
          ..where((row) =>
              row.productId.equals('tracked') & row.isDefault.equals(true)))
        .getSingle();
    expect(defaultVariant.id, 'default:tracked');
    expect(defaultVariant.quantity, 2);

    await productService.update(
      'tracked',
      const ProductsCompanion(quantity: drift.Value(5)),
    );
    await productService.update(
      'tracked',
      const ProductsCompanion(quantity: drift.Value(0)),
    );
    await expectLater(
      productService.update(
        'tracked',
        const ProductsCompanion(sku: drift.Value('TRACKED-UPDATED')),
      ),
      throwsA(isA<ValidationException>()),
    );
    await productService.update(
      'tracked',
      const ProductsCompanion(sellingPrice: drift.Value(12)),
    );

    final history = await database.select(database.stockTransactions).get();
    expect(history.map((row) => row.quantity), [2, 3, -5]);
    expect(history.every((row) => row.variantId == 'default:tracked'), isTrue);
    expect((await products.getById('tracked')).quantity, 0);
    final updatedVariant = await (database.select(database.productVariants)
          ..where((row) => row.id.equals(defaultVariant.id)))
        .getSingle();
    expect(updatedVariant.quantity, 0);
    expect(updatedVariant.sku, isNull);
    expect(updatedVariant.sellingPrice, 12);
    expect(await database.select(database.auditEntries).get(), hasLength(4));
  });

  test('product creation is audited when opening quantity is zero', () async {
    await productService.create(productInput(id: 'catalog-item'));

    final audit = (await database.select(database.auditEntries).get()).single;
    expect(audit.action, AuditAction.create.index);
    expect(audit.entityType, AuditEntityType.product.index);
    expect(audit.entityId, 'catalog-item');
    expect(audit.newValue, contains('Quantity: 0'));
  });

  test('product metadata updates record changed fields without raw notes',
      () async {
    await productService.create(productInput(id: 'catalog-item'));

    await productService.update(
      'catalog-item',
      const ProductsCompanion(
        name: drift.Value('Updated product'),
        sellingPrice: drift.Value(12),
        notes: drift.Value('Private note'),
      ),
    );

    final audit = await database.select(database.auditEntries).get();
    expect(audit, hasLength(2));
    expect(audit.last.action, AuditAction.update.index);
    expect(audit.last.entityId, 'catalog-item');
    expect(audit.last.newValue, contains('Name'));
    expect(audit.last.newValue, contains('Selling price'));
    expect(audit.last.newValue, contains('Notes'));
    expect(audit.last.newValue, isNot(contains('Private note')));
  });

  test('product metadata update rolls back if audit insert fails', () async {
    await productService.create(productInput(id: 'catalog-item'));
    await database.customStatement('''
      CREATE TRIGGER fail_product_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.product.index}
      BEGIN
        SELECT RAISE(ABORT, 'injected product audit failure');
      END;
    ''');

    await expectLater(
      productService.update(
        'catalog-item',
        const ProductsCompanion(name: drift.Value('Changed name')),
      ),
      throwsA(anything),
    );

    expect((await products.getById('catalog-item')).name, 'Test product');
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('SKU and barcode are optional but unique ignoring case and whitespace',
      () async {
    await productService.create(
      productInput(id: 'coded-1', sku: ' SKU-1 ', barcode: ' BAR-1 '),
    );
    final normalized = await products.getById('coded-1');
    expect(normalized.sku, 'SKU-1');
    expect(normalized.barcode, 'BAR-1');

    await expectLater(
      productService.create(productInput(id: 'coded-2', sku: 'sku-1')),
      throwsA(isA<DuplicateRecordException>()),
    );
    await expectLater(
      productService.create(productInput(id: 'coded-3', barcode: 'bar-1')),
      throwsA(isA<DuplicateRecordException>()),
    );

    await productService.update(
      'coded-1',
      const ProductsCompanion(sku: drift.Value(' sku-1 ')),
    );
    expect((await products.getById('coded-1')).sku, 'sku-1');
  });

  test('concurrent product creation cannot duplicate a SKU', () async {
    final results = await Future.wait([
      productService.create(productInput(id: 'concurrent-1', sku: 'SKU-X')),
      productService.create(productInput(id: 'concurrent-2', sku: 'sku-x')),
    ].map((operation) async {
      try {
        await operation;
        return true;
      } on DuplicateRecordException {
        return false;
      }
    }));

    expect(results.where((created) => created), hasLength(1));
    expect(await database.select(database.products).get(), hasLength(1));
  });

  test('product creation rolls back when opening stock ledger fails', () async {
    await database.customStatement('''
      CREATE TRIGGER fail_product_ledger
      BEFORE INSERT ON stock_transactions
      BEGIN
        SELECT RAISE(ABORT, 'injected product ledger failure');
      END;
    ''');

    await expectLater(
      productService.create(productInput(id: 'rollback', quantity: 2)),
      throwsA(anything),
    );

    expect(await database.select(database.products).get(), isEmpty);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('repository quantity writes cannot bypass the stock ledger', () async {
    await productService.create(productInput(id: 'protected'));

    await expectLater(
      products.update(
        'protected',
        const ProductsCompanion(quantity: drift.Value(3)),
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      products.create(productInput(id: 'bypass', quantity: 3)),
      throwsA(isA<ValidationException>()),
    );

    expect((await products.getById('protected')).quantity, 0);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
  });
}
