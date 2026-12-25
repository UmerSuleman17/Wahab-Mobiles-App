import 'package:drift/drift.dart';

import 'tables/admin_table.dart';
import 'tables/app_settings_table.dart';
import 'tables/audit_entries_table.dart';
import 'tables/bank_accounts_table.dart';
import 'tables/business_table.dart';
import 'tables/cash_closings_table.dart';
import 'tables/cash_entries_table.dart';
import 'tables/categories_table.dart';
import 'tables/customer_payments_table.dart';
import 'tables/customers_table.dart';
import 'tables/expenses_table.dart';
import 'tables/products_table.dart';
import 'tables/product_variants_table.dart';
import 'tables/purchase_items_table.dart';
import 'tables/purchases_table.dart';
import 'tables/receipt_settings_table.dart';
import 'tables/receipts_table.dart';
import 'tables/reminders_table.dart';
import 'tables/sale_items_table.dart';
import 'tables/sales_table.dart';
import 'tables/stock_transactions_table.dart';
import 'tables/supplier_payments_table.dart';
import 'tables/suppliers_table.dart';

part 'app_database.g.dart';

/// Central offline-first SQLite database.
///
/// Repositories are the only layer that talks to this class directly, so a
/// REST/cloud data source can later replace it without touching services/UI.
@DriftDatabase(
  tables: [
    AdminEntries,
    BusinessEntries,
    AppSettings,
    Categories,
    Products,
    ProductVariants,
    Suppliers,
    Customers,
    Sales,
    SaleItems,
    Purchases,
    PurchaseItems,
    SupplierPayments,
    CustomerPayments,
    Expenses,
    StockTransactions,
    CashEntries,
    CashClosings,
    Receipts,
    ReceiptSettings,
    AuditEntries,
    Reminders,
    BankAccounts,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
        // Speeds up the most common lookups.
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_products_barcode ON products (barcode)');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_products_sku ON products (sku)');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_stock_tx_product ON stock_transactions (product_id, created_at)');
        await _createVariantIndexes();
        await _createProductCodeConstraints();
        await _createReceiptReferenceConstraints();
        await _createFinancialValueConstraints();
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_cash_created ON cash_entries (created_at)');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_sales_created ON sales (created_at)');
        await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_purchases_created ON purchases (created_at)');
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await m.addColumn(products, products.productType);
          await m.addColumn(products, products.brand);
          await m.addColumn(products, products.model);
          await m.addColumn(products, products.ram);
          await m.addColumn(products, products.storage);
          await m.addColumn(products, products.color);
        }
        if (from < 3) {
          await m.createTable(productVariants);
          await m.addColumn(saleItems, saleItems.variantId);
          await m.addColumn(purchaseItems, purchaseItems.variantId);
          await m.addColumn(stockTransactions, stockTransactions.variantId);
          await customStatement('''
            INSERT INTO product_variants (
              id, product_id, ram, storage, color, sku, barcode,
              purchase_price, selling_price, quantity, min_stock, is_default,
              created_at, updated_at
            )
            SELECT 'default:' || id, id, ram, storage, color, sku, barcode,
              purchase_price, selling_price, quantity, min_stock, 1,
              created_at, updated_at
            FROM products
          ''');
          await customStatement('''
            UPDATE sale_items
            SET variant_id = 'default:' || product_id
          ''');
          await customStatement('''
            UPDATE purchase_items
            SET variant_id = 'default:' || product_id
          ''');
          await customStatement('''
            UPDATE stock_transactions
            SET variant_id = 'default:' || product_id
          ''');
          await _createVariantIndexes();
        }
        if (from < 4) {
          await m.addColumn(customerPayments, customerPayments.isVoided);
          await customStatement('''
            UPDATE customer_payments
            SET is_voided = 1
            WHERE sale_id IN (
              SELECT id FROM sales WHERE is_voided = 1
            )
          ''');
        }
        if (from < 5) {
          final accountTable = await customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'bank_accounts'",
          ).get();
          if (accountTable.isEmpty) await m.createTable(bankAccounts);
        }
        if (from < 6) {
          if (!await _hasColumn('sales', 'bank_account_id')) {
            await m.addColumn(sales, sales.bankAccountId);
          }
          if (!await _hasColumn('purchases', 'bank_account_id')) {
            await m.addColumn(purchases, purchases.bankAccountId);
          }
          if (!await _hasColumn('customer_payments', 'bank_account_id')) {
            await m.addColumn(
              customerPayments,
              customerPayments.bankAccountId,
            );
          }
          if (!await _hasColumn('supplier_payments', 'bank_account_id')) {
            await m.addColumn(
              supplierPayments,
              supplierPayments.bankAccountId,
            );
          }
          if (!await _hasColumn('expenses', 'bank_account_id')) {
            await m.addColumn(expenses, expenses.bankAccountId);
          }
        }
        if (from < 7) {
          await _createProductCodeConstraints();
        }
        if (from < 8) {
          await _createReceiptReferenceConstraints();
        }
        if (from < 9) {
          await _createFinancialValueConstraints();
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<bool> _hasColumn(String tableName, String columnName) async {
    final rows = await customSelect('PRAGMA table_info($tableName)').get();
    return rows.any((row) => row.data['name'] == columnName);
  }

  Future<void> _createVariantIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_product_variants_product ON product_variants (product_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_product_variants_sku ON product_variants (sku)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_product_variants_barcode ON product_variants (barcode)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_product_variant_default ON product_variants (product_id) WHERE is_default = 1',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sale_items_variant ON sale_items (variant_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_purchase_items_variant ON purchase_items (variant_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_stock_tx_variant ON stock_transactions (variant_id, created_at)',
    );
  }

  Future<void> _createProductCodeConstraints() async {
    final codeTables = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name IN ('products', 'product_variants')",
    ).get();
    if (codeTables.length != 2) return;

    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS product_codes_unique_insert
      BEFORE INSERT ON products
      WHEN
        (NEW.sku IS NOT NULL AND trim(NEW.sku) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.id AND lower(trim(p.sku)) = lower(trim(NEW.sku)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE lower(trim(v.sku)) = lower(trim(NEW.sku))
              AND (v.product_id <> NEW.id OR v.is_default = 0))
        ))
        OR (NEW.barcode IS NOT NULL AND trim(NEW.barcode) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.id AND lower(trim(p.barcode)) = lower(trim(NEW.barcode)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE lower(trim(v.barcode)) = lower(trim(NEW.barcode))
              AND (v.product_id <> NEW.id OR v.is_default = 0))
        ))
      BEGIN
        SELECT RAISE(ABORT, 'Duplicate product SKU or barcode');
      END
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS product_codes_unique_update
      BEFORE UPDATE OF sku, barcode ON products
      WHEN
        (NEW.sku IS NOT NULL AND trim(NEW.sku) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.id AND lower(trim(p.sku)) = lower(trim(NEW.sku)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE lower(trim(v.sku)) = lower(trim(NEW.sku))
              AND (v.product_id <> NEW.id OR v.is_default = 0))
        ))
        OR (NEW.barcode IS NOT NULL AND trim(NEW.barcode) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.id AND lower(trim(p.barcode)) = lower(trim(NEW.barcode)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE lower(trim(v.barcode)) = lower(trim(NEW.barcode))
              AND (v.product_id <> NEW.id OR v.is_default = 0))
        ))
      BEGIN
        SELECT RAISE(ABORT, 'Duplicate product SKU or barcode');
      END
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS product_variant_codes_unique_insert
      BEFORE INSERT ON product_variants
      WHEN
        (NEW.sku IS NOT NULL AND trim(NEW.sku) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.product_id AND lower(trim(p.sku)) = lower(trim(NEW.sku)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE v.id <> NEW.id AND lower(trim(v.sku)) = lower(trim(NEW.sku)))
        ))
        OR (NEW.barcode IS NOT NULL AND trim(NEW.barcode) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.product_id AND lower(trim(p.barcode)) = lower(trim(NEW.barcode)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE v.id <> NEW.id AND lower(trim(v.barcode)) = lower(trim(NEW.barcode)))
        ))
      BEGIN
        SELECT RAISE(ABORT, 'Duplicate product SKU or barcode');
      END
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS product_variant_codes_unique_update
      BEFORE UPDATE OF sku, barcode ON product_variants
      WHEN
        (NEW.sku IS NOT NULL AND trim(NEW.sku) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.product_id AND lower(trim(p.sku)) = lower(trim(NEW.sku)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE v.id <> NEW.id AND lower(trim(v.sku)) = lower(trim(NEW.sku)))
        ))
        OR (NEW.barcode IS NOT NULL AND trim(NEW.barcode) <> '' AND (
          EXISTS (SELECT 1 FROM products p
            WHERE p.id <> NEW.product_id AND lower(trim(p.barcode)) = lower(trim(NEW.barcode)))
          OR EXISTS (SELECT 1 FROM product_variants v
            WHERE v.id <> NEW.id AND lower(trim(v.barcode)) = lower(trim(NEW.barcode)))
        ))
      BEGIN
        SELECT RAISE(ABORT, 'Duplicate product SKU or barcode');
      END
    ''');
  }

  Future<void> _createReceiptReferenceConstraints() async {
    const receiptTables = <(String, int)>[
      ('sales', 0),
      ('purchases', 1),
      ('supplier_payments', 2),
      ('customer_payments', 3),
    ];
    final tables = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name IN ('receipts', 'sales', 'purchases', "
      "'supplier_payments', 'customer_payments')",
    ).get();
    if (tables.length != 5) return;

    final matchingTransaction = receiptTables.map((entry) {
      final (table, type) = entry;
      return '(NEW.type = $type AND EXISTS '
          '(SELECT 1 FROM $table t WHERE t.id = NEW.transaction_id))';
    }).join(' OR ');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS receipt_transaction_matches_type
      BEFORE INSERT ON receipts
      WHEN NOT ($matchingTransaction)
      BEGIN
        SELECT RAISE(ABORT, 'Receipt transaction does not match receipt type');
      END
    ''');
    await customStatement('''
      CREATE TRIGGER IF NOT EXISTS receipt_transaction_matches_type_update
      BEFORE UPDATE OF type, transaction_id ON receipts
      WHEN NOT ($matchingTransaction)
      BEGIN
        SELECT RAISE(ABORT, 'Receipt transaction does not match receipt type');
      END
    ''');

    for (final (table, type) in receiptTables) {
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS receipt_${table}_delete_restrict
        BEFORE DELETE ON $table
        WHEN EXISTS (
          SELECT 1 FROM receipts r
          WHERE r.type = $type AND r.transaction_id = OLD.id
        )
        BEGIN
          SELECT RAISE(ABORT, 'Transaction has a saved receipt');
        END
      ''');
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS receipt_${table}_id_update_restrict
        BEFORE UPDATE OF id ON $table
        WHEN NEW.id <> OLD.id AND EXISTS (
          SELECT 1 FROM receipts r
          WHERE r.type = $type AND r.transaction_id = OLD.id
        )
        BEGIN
          SELECT RAISE(ABORT, 'Transaction has a saved receipt');
        END
      ''');
    }
  }

  Future<void> _createFinancialValueConstraints() async {
    const constraints =
        <(String, List<String>, List<String>, List<String>, List<String>)>[
      (
        'products',
        ['purchase_price', 'selling_price'],
        [],
        ['quantity'],
        ['min_stock']
      ),
      (
        'product_variants',
        ['purchase_price', 'selling_price'],
        [],
        ['quantity'],
        ['min_stock']
      ),
      ('sales', ['total', 'discount', 'amount_received'], [], [], []),
      ('sale_items', ['unit_price', 'total'], ['quantity'], [], []),
      ('purchases', ['total', 'discount', 'amount_paid'], [], [], []),
      ('purchase_items', ['unit_price', 'total'], ['quantity'], [], []),
      ('customer_payments', [], ['amount'], [], []),
      ('supplier_payments', [], ['amount'], [], []),
      ('expenses', [], ['amount'], [], []),
      ('cash_entries', [], [], ['amount'], []),
      (
        'cash_closings',
        [],
        [],
        ['opening_balance', 'expected_closing', 'actual_closing', 'difference'],
        [],
      ),
      ('stock_transactions', ['unit_price'], [], ['quantity', 'total'], []),
      ('receipts', ['total'], [], [], []),
      ('reminders', ['outstanding_amount'], [], [], []),
    ];

    final requiredTables = constraints.map((entry) => entry.$1).toSet();
    final tables = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ).get();
    final existingTables = tables.map((row) => row.data['name']).toSet();
    if (!requiredTables.every(existingTables.contains)) return;

    const maxFinite = '1.7976931348623157e308';
    for (final (
          table,
          nonnegative,
          positive,
          signedFinite,
          integerNonnegative,
        ) in constraints) {
      final conditions = <String>[
        for (final column in nonnegative)
          "(typeof(NEW.$column) NOT IN ('integer', 'real') "
              "OR NEW.$column < 0 OR NEW.$column > $maxFinite)",
        for (final column in positive)
          "(typeof(NEW.$column) NOT IN ('integer', 'real') "
              "OR NEW.$column <= 0 OR NEW.$column > $maxFinite)",
        for (final column in signedFinite)
          "(typeof(NEW.$column) NOT IN ('integer', 'real') "
              "OR NEW.$column < -$maxFinite OR NEW.$column > $maxFinite)",
        for (final column in integerNonnegative)
          "(typeof(NEW.$column) <> 'integer' OR NEW.$column < 0)",
      ];
      final columns = <String>{
        ...nonnegative,
        ...positive,
        ...signedFinite,
        ...integerNonnegative,
      }.join(', ');

      for (final operation in ['INSERT', 'UPDATE']) {
        final action = operation == 'UPDATE' ? 'UPDATE OF $columns' : operation;
        await customStatement('''
          CREATE TRIGGER IF NOT EXISTS numeric_${table}_${operation.toLowerCase()}_guard
          BEFORE $action ON $table
          WHEN ${conditions.join(' OR ')}
          BEGIN
            SELECT RAISE(ABORT, 'Invalid numeric value in $table');
          END
        ''');
      }
    }
  }
}
