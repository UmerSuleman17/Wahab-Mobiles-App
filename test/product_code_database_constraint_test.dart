import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;

  Future<void> insertProduct(
    String id, {
    String? sku,
    String? barcode,
  }) {
    final now = DateTime.now();
    return database.into(database.products).insert(ProductsCompanion.insert(
          id: id,
          name: 'Product $id',
          purchasePrice: 1,
          sellingPrice: 2,
          sku: Value(sku),
          barcode: Value(barcode),
          createdAt: now,
          updatedAt: now,
        ));
  }

  Future<void> insertVariant(
    String id,
    String productId, {
    String? sku,
    String? barcode,
    bool isDefault = false,
  }) {
    final now = DateTime.now();
    return database
        .into(database.productVariants)
        .insert(ProductVariantsCompanion.insert(
          id: id,
          productId: productId,
          purchasePrice: 1,
          sellingPrice: 2,
          sku: Value(sku),
          barcode: Value(barcode),
          isDefault: Value(isDefault),
          createdAt: now,
          updatedAt: now,
        ));
  }

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
  });

  tearDown(() => database.close());

  test('database rejects normalized duplicate product and variant codes',
      () async {
    await insertProduct('product-1', sku: '  SKU-1 ');
    await expectLater(
      insertProduct('product-2', sku: 'sku-1'),
      throwsA(anything),
    );

    await insertProduct('product-3');
    await insertVariant('variant-1', 'product-3', barcode: ' 12345 ');
    await expectLater(
      insertVariant('variant-2', 'product-3', barcode: '12345'),
      throwsA(anything),
    );
    await expectLater(
      insertVariant('variant-cross-product', 'product-3', sku: ' sku-1 '),
      throwsA(anything),
    );
  });

  test('database allows a default variant to mirror its product codes',
      () async {
    await insertProduct('product-1', sku: 'SKU-1', barcode: '12345');
    await insertVariant(
      'default:product-1',
      'product-1',
      sku: 'SKU-1',
      barcode: '12345',
      isDefault: true,
    );
  });

  test('database rejects code conflicts on product and variant updates',
      () async {
    await insertProduct('product-1', sku: 'SKU-1');
    await insertProduct('product-2');
    await insertProduct('product-3');
    await insertVariant('variant-1', 'product-3', barcode: '12345');
    await insertVariant('variant-2', 'product-2');

    await expectLater(
      database.customStatement(
          "UPDATE products SET sku = ' sku-1 ' WHERE id = 'product-2'"),
      throwsA(anything),
    );
    await expectLater(
      database.customStatement(
          "UPDATE product_variants SET barcode = ' 12345 ' WHERE id = 'variant-2'"),
      throwsA(anything),
    );
  });
}
