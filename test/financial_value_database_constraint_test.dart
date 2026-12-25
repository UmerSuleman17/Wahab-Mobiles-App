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
  final now = DateTime(2026, 12, 10);

  Future<void> insertProduct() => database.into(database.products).insert(
        ProductsCompanion.insert(
          id: 'product-1',
          name: 'Test product',
          purchasePrice: 1,
          sellingPrice: 2,
          createdAt: now,
          updatedAt: now,
        ),
      );

  Future<void> insertSale() => database.into(database.sales).insert(
        SalesCompanion.insert(
          id: 'sale-1',
          total: 10,
          paymentMethod: 0,
          paymentStatus: 0,
          saleType: 0,
          createdAt: now,
        ),
      );

  Future<void> insertSupplier() => database.into(database.suppliers).insert(
        SuppliersCompanion.insert(
          id: 'supplier-1',
          name: 'Test supplier',
          createdAt: now,
        ),
      );

  Future<void> insertPurchase() => database.into(database.purchases).insert(
        PurchasesCompanion.insert(
          id: 'purchase-1',
          supplierId: 'supplier-1',
          total: 10,
          paymentMethod: 0,
          paymentStatus: 0,
          createdAt: now,
        ),
      );

  Future<void> insertCustomer() => database.into(database.customers).insert(
        CustomersCompanion.insert(
          id: 'customer-1',
          name: 'Test customer',
          createdAt: now,
        ),
      );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
  });

  tearDown(() => database.close());

  test('product prices stay nonnegative and stock remains finite', () async {
    await insertProduct();

    await expectLater(
      database.customStatement(
        "UPDATE products SET purchase_price = -1 WHERE id = 'product-1'",
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      database.customStatement(
        "UPDATE products SET selling_price = 1e999 WHERE id = 'product-1'",
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      database.customStatement(
        "UPDATE products SET selling_price = 'not-a-number' WHERE id = 'product-1'",
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      database.customStatement(
        "UPDATE products SET min_stock = -1 WHERE id = 'product-1'",
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      database.customStatement(
        "UPDATE products SET min_stock = 1.5 WHERE id = 'product-1'",
      ),
      throwsA(isA<Exception>()),
    );

    // Negative stock is supported by the existing allow-negative-stock setting.
    await database.customStatement(
      "UPDATE products SET quantity = -1 WHERE id = 'product-1'",
    );
    await expectLater(
      database.customStatement(
        "UPDATE products SET quantity = 1e999 WHERE id = 'product-1'",
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('variant prices and stock have the same database bounds', () async {
    await insertProduct();
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'variant-1',
            productId: 'product-1',
            purchasePrice: 1,
            sellingPrice: 2,
            createdAt: now,
            updatedAt: now,
          ),
        );

    await expectLater(
      database.customStatement(
        "UPDATE product_variants SET selling_price = -1 WHERE id = 'variant-1'",
      ),
      throwsA(isA<Exception>()),
    );
    await database.customStatement(
      "UPDATE product_variants SET quantity = -1 WHERE id = 'variant-1'",
    );
    await expectLater(
      database.customStatement(
        "UPDATE product_variants SET quantity = 1e999 WHERE id = 'variant-1'",
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('sale and purchase lines require positive finite quantities', () async {
    await insertProduct();
    await insertSale();
    await expectLater(
      database.customStatement('''
        INSERT INTO sale_items (id, sale_id, product_id, quantity, unit_price, total)
        VALUES ('sale-item-1', 'sale-1', 'product-1', 0, 2, 0)
      '''),
      throwsA(isA<Exception>()),
    );

    await insertSupplier();
    await insertPurchase();
    await expectLater(
      database.customStatement('''
        INSERT INTO purchase_items (id, purchase_id, product_id, quantity, unit_price, total)
        VALUES ('purchase-item-1', 'purchase-1', 'product-1', -1, 2, -2)
      '''),
      throwsA(isA<Exception>()),
    );
  });

  test('transaction amounts are finite and nonnegative', () async {
    await insertSale();
    await expectLater(
      database
          .customStatement("UPDATE sales SET total = -1 WHERE id = 'sale-1'"),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      database.customStatement(
        "UPDATE sales SET amount_received = 1e999 WHERE id = 'sale-1'",
      ),
      throwsA(isA<Exception>()),
    );

    await insertSupplier();
    await insertPurchase();
    await expectLater(
      database.customStatement(
        "UPDATE purchases SET discount = -1 WHERE id = 'purchase-1'",
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('payments and expenses require positive finite amounts', () async {
    await insertCustomer();
    await expectLater(
      database.into(database.customerPayments).insert(
            CustomerPaymentsCompanion.insert(
              id: 'customer-payment-1',
              customerId: 'customer-1',
              amount: 0,
              paymentMethod: 0,
              createdAt: now,
            ),
          ),
      throwsA(isA<Exception>()),
    );

    await insertSupplier();
    await expectLater(
      database.into(database.supplierPayments).insert(
            SupplierPaymentsCompanion.insert(
              id: 'supplier-payment-1',
              supplierId: 'supplier-1',
              amount: double.infinity,
              paymentMethod: 0,
              createdAt: now,
            ),
          ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      database.into(database.expenses).insert(
            ExpensesCompanion.insert(
              id: 'expense-1',
              category: 0,
              amount: 0,
              description: 'Expense',
              paymentMethod: 0,
              createdAt: now,
            ),
          ),
      throwsA(isA<Exception>()),
    );
  });

  test('cash and stock reversals keep signed finite ledger values', () async {
    await insertProduct();
    await database.into(database.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: 'cash-reversal-1',
            type: 0,
            amount: -2,
            description: 'Cash reversal',
            createdAt: now,
          ),
        );
    await database.into(database.stockTransactions).insert(
          StockTransactionsCompanion.insert(
            id: 'stock-out-1',
            productId: 'product-1',
            type: 0,
            quantity: -1,
            unitPrice: 2,
            total: -2,
            createdAt: now,
          ),
        );

    await expectLater(
      database.customStatement(
        "UPDATE cash_entries SET amount = 1e999 WHERE id = 'cash-reversal-1'",
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      database.customStatement(
        "UPDATE stock_transactions SET quantity = -1e999 WHERE id = 'stock-out-1'",
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('v8 databases install numeric guards during upgrade', () async {
    final directory = await Directory.systemTemp.createTemp('wm-db-guards-');
    final file = File('${directory.path}/legacy-v8.db');
    final oldWarningSetting =
        driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    AppDatabase? activeDatabase;
    try {
      final v8Database = AppDatabase(NativeDatabase(file));
      activeDatabase = v8Database;
      await v8Database.customSelect('SELECT 1').get();
      await v8Database.customStatement(
        'DROP TRIGGER numeric_products_insert_guard',
      );
      await v8Database.customStatement(
        'DROP TRIGGER numeric_products_update_guard',
      );
      await v8Database.into(v8Database.products).insert(
            ProductsCompanion.insert(
              id: 'legacy-product',
              name: 'Legacy product',
              purchasePrice: 1,
              sellingPrice: -2,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await v8Database.customStatement('PRAGMA user_version = 8');
      await v8Database.close();
      activeDatabase = null;

      final upgraded = AppDatabase(NativeDatabase(file));
      activeDatabase = upgraded;
      await upgraded.customSelect('SELECT 1').get();
      expect(upgraded.schemaVersion, 9);
      expect(
        (await upgraded.select(upgraded.products).getSingle()).sellingPrice,
        -2,
      );
      await expectLater(
        upgraded.customStatement(
          "UPDATE products SET selling_price = -3 WHERE id = 'legacy-product'",
        ),
        throwsA(isA<Exception>()),
      );
      await upgraded.customStatement(
        "UPDATE products SET selling_price = 2 WHERE id = 'legacy-product'",
      );
      expect(
        (await upgraded.select(upgraded.products).getSingle()).sellingPrice,
        2,
      );
    } finally {
      await activeDatabase?.close();
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = oldWarningSetting;
      await directory.delete(recursive: true);
    }
  });
}
