import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:wm_app/core/database/app_database.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late Directory directory;
  late AppDatabase database;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wm-product-v1-');
  });

  tearDown(() async {
    await database.close();
    await directory.delete(recursive: true);
  });

  test('v1 upgrade preserves product and financial history in default variants',
      () async {
    final file = File('${directory.path}/legacy.db');
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute('CREATE TABLE categories (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('CREATE TABLE customers (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('CREATE TABLE suppliers (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute(
        'CREATE TABLE supplier_payments (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('CREATE TABLE expenses (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('''
      CREATE TABLE sales (
        id TEXT NOT NULL PRIMARY KEY,
        is_voided INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute('CREATE TABLE purchases (id TEXT NOT NULL PRIMARY KEY)');
    raw.execute('''
      CREATE TABLE customer_payments (
        id TEXT NOT NULL PRIMARY KEY,
        customer_id TEXT NOT NULL REFERENCES customers(id),
        sale_id TEXT REFERENCES sales(id),
        amount REAL NOT NULL,
        payment_method INTEGER NOT NULL,
        reference TEXT,
        notes TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE sale_items (
        id TEXT NOT NULL PRIMARY KEY,
        sale_id TEXT NOT NULL REFERENCES sales(id),
        product_id TEXT NOT NULL REFERENCES products(id),
        quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        total REAL NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE purchase_items (
        id TEXT NOT NULL PRIMARY KEY,
        purchase_id TEXT NOT NULL REFERENCES purchases(id),
        product_id TEXT NOT NULL REFERENCES products(id),
        quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        total REAL NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE stock_transactions (
        id TEXT NOT NULL PRIMARY KEY,
        product_id TEXT NOT NULL REFERENCES products(id),
        type INTEGER NOT NULL,
        quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        total REAL NOT NULL,
        reference_id TEXT,
        reason TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      CREATE TABLE receipts (
        id TEXT NOT NULL PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        receipt_number TEXT NOT NULL
      )
    ''');
    raw.execute("INSERT INTO categories (id) VALUES ('legacy-category')");
    raw.execute("INSERT INTO suppliers (id) VALUES ('legacy-supplier')");
    final createdAt = DateTime(2026, 10, 27, 12);
    final updatedAt = createdAt.add(const Duration(seconds: 1));
    raw.execute('''
      CREATE TABLE products (
        id TEXT NOT NULL PRIMARY KEY,
        name TEXT NOT NULL,
        sku TEXT,
        barcode TEXT,
        category_id TEXT REFERENCES categories(id),
        purchase_price REAL NOT NULL,
        selling_price REAL NOT NULL,
        quantity REAL NOT NULL DEFAULT 0,
        min_stock INTEGER NOT NULL DEFAULT 5,
        supplier_id TEXT REFERENCES suppliers(id),
        image_path TEXT,
        notes TEXT,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    raw.execute('''
      INSERT INTO products (
        id, name, sku, barcode, category_id, purchase_price, selling_price,
        quantity, min_stock, supplier_id, image_path, notes, created_at,
        updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''', [
      'legacy-product',
      'Galaxy A55',
      'A55-NAVY',
      '8901234567890',
      'legacy-category',
      85000.0,
      95000.0,
      4.0,
      2,
      'legacy-supplier',
      'phone.png',
      'Legacy notes',
      createdAt.millisecondsSinceEpoch ~/ 1000,
      updatedAt.millisecondsSinceEpoch ~/ 1000,
    ]);
    raw.execute("INSERT INTO sales (id) VALUES ('legacy-sale')");
    raw.execute("INSERT INTO purchases (id) VALUES ('legacy-purchase')");
    raw.execute('''
      INSERT INTO sale_items (id, sale_id, product_id, quantity, unit_price, total)
      VALUES ('legacy-sale-item', 'legacy-sale', 'legacy-product', 1, 95000, 95000)
    ''');
    raw.execute('''
      INSERT INTO purchase_items (
        id, purchase_id, product_id, quantity, unit_price, total
      ) VALUES ('legacy-purchase-item', 'legacy-purchase', 'legacy-product', 2, 85000, 170000)
    ''');
    raw.execute('''
      INSERT INTO stock_transactions (
        id, product_id, type, quantity, unit_price, total, reference_id,
        reason, created_at
      ) VALUES ('legacy-stock', 'legacy-product', 0, 4, 85000, 340000,
        'legacy-opening', 'Opening stock', ?)
    ''', [createdAt.millisecondsSinceEpoch ~/ 1000]);
    raw.execute('''
      INSERT INTO receipts (id, transaction_id, receipt_number)
      VALUES ('legacy-receipt', 'legacy-sale', 'SL-20261027-0001')
    ''');
    raw.execute('PRAGMA user_version = 1');
    raw.dispose();

    database = AppDatabase(NativeDatabase(file));
    await database.customSelect('SELECT 1').get();
    final product = await database.select(database.products).getSingle();

    final variantTable = await database
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'product_variants'",
        )
        .getSingleOrNull();
    expect(variantTable, isNotNull);
    expect(database.schemaVersion, 9);
    expect(product.id, 'legacy-product');
    expect(product.name, 'Galaxy A55');
    expect(product.sku, 'A55-NAVY');
    expect(product.barcode, '8901234567890');
    expect(product.categoryId, 'legacy-category');
    expect(product.supplierId, 'legacy-supplier');
    expect(product.imagePath, 'phone.png');
    expect(product.purchasePrice, 85000);
    expect(product.sellingPrice, 95000);
    expect(product.quantity, 4);
    expect(product.minStock, 2);
    expect(product.notes, 'Legacy notes');
    expect(product.productType, 'general');
    expect(product.brand, isNull);
    expect(product.model, isNull);
    expect(product.ram, isNull);
    expect(product.storage, isNull);
    expect(product.color, isNull);
    expect(product.createdAt, createdAt);
    expect(product.updatedAt, updatedAt);

    final variants =
        await database.customSelect('SELECT * FROM product_variants').get();
    expect(variants, hasLength(1));
    expect(variants.single.data['id'], 'default:legacy-product');
    expect(variants.single.data['product_id'], 'legacy-product');
    expect(variants.single.data['sku'], 'A55-NAVY');
    expect(variants.single.data['barcode'], '8901234567890');
    expect(variants.single.data['purchase_price'], 85000);
    expect(variants.single.data['selling_price'], 95000);
    expect(variants.single.data['quantity'], 4);
    expect(variants.single.data['min_stock'], 2);
    expect(variants.single.data['is_default'], 1);

    final duplicateProduct = ProductsCompanion.insert(
      id: 'duplicate-product',
      name: 'Duplicate product',
      purchasePrice: 1,
      sellingPrice: 2,
      sku: const drift.Value('a55-navy'),
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
    await expectLater(
      database.into(database.products).insert(duplicateProduct),
      throwsA(anything),
    );

    expect(
      (await database.customSelect('SELECT variant_id FROM sale_items').get())
          .single
          .data['variant_id'],
      'default:legacy-product',
    );
    expect(
      (await database
              .customSelect('SELECT variant_id FROM purchase_items')
              .get())
          .single
          .data['variant_id'],
      'default:legacy-product',
    );
    expect(
      (await database
              .customSelect('SELECT variant_id FROM stock_transactions')
              .get())
          .single
          .data['variant_id'],
      'default:legacy-product',
    );
    expect(
      (await database.customSelect('SELECT * FROM receipts').get()).single.data,
      {
        'id': 'legacy-receipt',
        'transaction_id': 'legacy-sale',
        'receipt_number': 'SL-20261027-0001',
      },
    );
    expect(
      await database.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );
  });
}
