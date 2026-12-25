import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value, Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/category_repository.dart';
import 'package:wm_app/data/repositories/customer_repository.dart';
import 'package:wm_app/data/repositories/customer_payment_repository.dart';
import 'package:wm_app/data/repositories/product_repository.dart';
import 'package:wm_app/data/repositories/transaction_repository.dart';
import 'package:wm_app/services/customer_payment_service.dart';
import 'package:wm_app/services/expense_service.dart';
import 'package:wm_app/services/purchase_service.dart';
import 'package:wm_app/services/report_service.dart';
import 'package:wm_app/services/receipt_service.dart';
import 'package:wm_app/services/sale_service.dart';
import 'package:wm_app/services/supplier_payment_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late SaleService sales;
  late PurchaseService purchases;
  late CustomerPaymentService customerPayments;
  late SupplierPaymentService supplierPayments;
  late ExpenseService expenses;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    sales = SaleService(database);
    purchases = PurchaseService(database);
    customerPayments = CustomerPaymentService(database);
    supplierPayments = SupplierPaymentService(database);
    expenses = ExpenseService(database);
  });

  tearDown(() async => database.close());

  Future<void> insertProduct({double quantity = 10}) async {
    final now = DateTime.now();
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'product-1',
            name: 'Test product',
            purchasePrice: 4,
            sellingPrice: 10,
            quantity: Value(quantity),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> insertCustomer(String id) async {
    await database.into(database.customers).insert(
          CustomersCompanion.insert(
            id: id,
            name: 'Customer $id',
            createdAt: DateTime.now(),
          ),
        );
  }

  Future<void> insertSupplier(String id) async {
    await database.into(database.suppliers).insert(
          SuppliersCompanion.insert(
            id: id,
            name: 'Supplier $id',
            createdAt: DateTime.now(),
          ),
        );
  }

  Future<String> insertBankAccount() async {
    const id = 'bank-account-1';
    final now = DateTime.now();
    await database.into(database.bankAccounts).insert(
          BankAccountsCompanion.insert(
            id: id,
            bankName: 'Example Bank',
            accountHolder: 'Shop Owner',
            maskedIdentifier: '•••• 7890',
            requiresReentry: const Value(false),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> expectNoSaleWrites() async {
    expect(await database.select(database.sales).get(), isEmpty);
    expect(await database.select(database.saleItems).get(), isEmpty);
    expect(await database.select(database.receipts).get(), isEmpty);
    expect(await database.select(database.customerPayments).get(), isEmpty);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  }

  Future<void> expectNoPurchaseWrites() async {
    expect(await database.select(database.purchases).get(), isEmpty);
    expect(await database.select(database.purchaseItems).get(), isEmpty);
    expect(await database.select(database.receipts).get(), isEmpty);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.stockTransactions).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  }

  test('sale and purchase reversals retain the original variant', () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    final now = DateTime.now();
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'variant-blue',
            productId: 'product-1',
            color: const Value('Blue'),
            purchasePrice: 4,
            sellingPrice: 10,
            quantity: const Value(4),
            createdAt: now,
            updatedAt: now,
          ),
        );
    const saleItems = [
      LineItemInput(
        productId: 'product-1',
        variantId: 'variant-blue',
        quantity: 2,
        unitPrice: 10,
      ),
    ];
    const purchaseItems = [
      LineItemInput(
        productId: 'product-1',
        variantId: 'variant-blue',
        quantity: 3,
        unitPrice: 8,
      ),
    ];

    final saleId = await sales.createCashSale(saleItems, PaymentMethod.cash);
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      purchaseItems,
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    await sales.voidSale(saleId);
    await purchases.voidPurchase(purchaseId);

    expect(
      (await database.select(database.saleItems).getSingle()).variantId,
      'variant-blue',
    );
    expect(
      (await database.select(database.purchaseItems).getSingle()).variantId,
      'variant-blue',
    );
    final stockRows = await database.select(database.stockTransactions).get();
    expect(stockRows, hasLength(4));
    expect(stockRows.every((row) => row.variantId == 'variant-blue'), isTrue);
    expect(
      (await (database.select(database.productVariants)
                ..where((row) => row.id.equals('variant-blue')))
              .getSingle())
          .quantity,
      4,
    );
    expect(
      (await database.select(database.products).getSingle()).quantity,
      4,
    );
    expect(await database.select(database.receipts).get(), hasLength(2));
  });

  test('failed sale audit rolls back receipt, stock, and cash writes',
      () async {
    await insertProduct();
    await database.customStatement('''
      CREATE TRIGGER reject_sale_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.sale.index}
      BEGIN SELECT RAISE(ABORT, 'injected sale audit failure'); END
    ''');

    await expectLater(
      sales.createCashSale(
        const [
          LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)
        ],
        PaymentMethod.cash,
      ),
      throwsA(anything),
    );

    await expectNoSaleWrites();
    expect(
      (await (database.select(database.products)
                ..where((row) => row.id.equals('product-1')))
              .getSingle())
          .quantity,
      10,
    );
  });

  test('failed sale void audit rolls back sale, stock, and cash reversals',
      () async {
    await insertProduct();
    final saleId = await sales.createCashSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
    );
    await database.customStatement('''
      CREATE TRIGGER reject_sale_void_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.sale.index}
        AND NEW.action = ${AuditAction.void_.index}
      BEGIN SELECT RAISE(ABORT, 'injected sale void audit failure'); END
    ''');

    await expectLater(sales.voidSale(saleId), throwsA(anything));

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final product = await (database.select(database.products)
          ..where((row) => row.id.equals('product-1')))
        .getSingle();
    final receipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.transactionId == saleId);
    final cashEntries = await database.select(database.cashEntries).get();
    final stockEntries =
        await database.select(database.stockTransactions).get();

    expect(sale.isVoided, isFalse);
    expect(product.quantity, 9);
    expect(cashEntries.map((row) => row.amount), [10]);
    expect(cashEntries.single.referenceId, saleId);
    expect(stockEntries.map((row) => row.quantity), [-1]);
    expect(await database.select(database.auditEntries).get(), hasLength(1));
    expect(
      (await ReceiptService(database).getReceiptData(receipt.id))?.isVoided,
      isFalse,
    );
  });

  test('sales reject invalid line values and discounts before writing',
      () async {
    await insertProduct();
    final invalidItems = <List<LineItemInput>>[
      const [LineItemInput(productId: 'product-1', quantity: 0, unitPrice: 10)],
      const [
        LineItemInput(productId: 'product-1', quantity: -1, unitPrice: 10)
      ],
      const [
        LineItemInput(
            productId: 'product-1', quantity: double.nan, unitPrice: 10)
      ],
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 0)],
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: -1)],
      const [
        LineItemInput(
            productId: 'product-1', quantity: 1, unitPrice: double.infinity)
      ],
      const [
        LineItemInput(
          productId: 'product-1',
          quantity: 1e308,
          unitPrice: 1e308,
        ),
      ],
      const [LineItemInput(productId: ' ', quantity: 1, unitPrice: 10)],
    ];

    for (final items in invalidItems) {
      await expectLater(
        sales.createCashSale(items, PaymentMethod.cash),
        throwsA(isA<ValidationException>()),
      );
    }
    for (final discount in [-1.0, 11.0, double.nan, double.infinity]) {
      await expectLater(
        sales.createCashSale(
          const [
            LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)
          ],
          PaymentMethod.cash,
          discount: discount,
        ),
        throwsA(isA<ValidationException>()),
      );
    }

    await expectNoSaleWrites();
    expect(
      (await (database.select(database.products)
                ..where((row) => row.id.equals('product-1')))
              .getSingle())
          .quantity,
      10,
    );
  });

  test('credit sales reject invalid customer and received amounts', () async {
    await insertProduct();
    await insertCustomer('customer-1');
    const items = [
      LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10),
    ];

    for (final amount in [-1.0, double.nan, double.infinity, 0.004, 10.01]) {
      await expectLater(
        sales.createCreditSale(
          items,
          'customer-1',
          amount,
          null,
        ),
        throwsA(isA<AppException>()),
      );
    }
    await expectLater(
      sales.createCreditSale(items, ' ', 0, null),
      throwsA(isA<ValidationException>()),
    );

    await expectNoSaleWrites();
  });

  test('purchases reject invalid prices, discounts, payments, and statuses',
      () async {
    await insertProduct();
    await insertSupplier('supplier-1');
    const items = [
      LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10),
    ];

    for (final amount in [-1.0, double.nan, double.infinity, 0.004, 10.01]) {
      await expectLater(
        purchases.createPurchase(
          'supplier-1',
          items,
          PaymentMethod.cash,
          PaymentStatus.pending,
          amountPaid: amount,
        ),
        throwsA(isA<AppException>()),
      );
    }
    await expectLater(
      purchases.createPurchase(
        'supplier-1',
        items,
        PaymentMethod.cash,
        PaymentStatus.partiallyPaid,
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      purchases.createPurchase(
        'supplier-1',
        items,
        PaymentMethod.cash,
        PaymentStatus.pending,
        amountPaid: 5,
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      purchases.createPurchase(
        'supplier-1',
        items,
        PaymentMethod.cash,
        PaymentStatus.paid,
        amountPaid: 5,
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      purchases.createPurchase(
        'supplier-1',
        items,
        PaymentMethod.cash,
        PaymentStatus.pending,
        discount: 10,
      ),
      throwsA(isA<ValidationException>()),
    );

    await expectNoPurchaseWrites();
    expect(
      (await (database.select(database.products)
                ..where((row) => row.id.equals('product-1')))
              .getSingle())
          .quantity,
      10,
    );
  });

  test('paid purchases with an omitted payment still record the full amount',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.paid,
    );

    final purchase = await (database.select(database.purchases)
          ..where((row) => row.id.equals(purchaseId)))
        .getSingle();
    expect(purchase.total, 10);
    expect(purchase.amountPaid, 10);
    expect(purchase.paymentStatus, PaymentStatus.paid.index);
    expect(
        (await database.select(database.cashEntries).get()).single.amount, -10);
  });

  test('failed purchase audit rolls back receipt, stock, and cash writes',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    await database.customStatement('''
      CREATE TRIGGER reject_purchase_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.purchase.index}
      BEGIN SELECT RAISE(ABORT, 'injected purchase audit failure'); END
    ''');

    await expectLater(
      purchases.createPurchase(
        'supplier-1',
        const [
          LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)
        ],
        PaymentMethod.cash,
        PaymentStatus.paid,
      ),
      throwsA(anything),
    );

    await expectNoPurchaseWrites();
    expect(
      (await (database.select(database.products)
                ..where((row) => row.id.equals('product-1')))
              .getSingle())
          .quantity,
      0,
    );
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 0);
  });

  test('failed purchase void audit rolls back stock and cash reversals',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.paid,
    );
    await database.customStatement('''
      CREATE TRIGGER reject_purchase_void_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.purchase.index}
        AND NEW.action = ${AuditAction.void_.index}
      BEGIN SELECT RAISE(ABORT, 'injected purchase void audit failure'); END
    ''');

    await expectLater(
      purchases.voidPurchase(purchaseId),
      throwsA(anything),
    );

    final purchase = await (database.select(database.purchases)
          ..where((row) => row.id.equals(purchaseId)))
        .getSingle();
    final product = await (database.select(database.products)
          ..where((row) => row.id.equals('product-1')))
        .getSingle();
    final receipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.transactionId == purchaseId);
    final cashEntries = await database.select(database.cashEntries).get();
    final stockEntries =
        await database.select(database.stockTransactions).get();

    expect(purchase.isVoided, isFalse);
    expect(product.quantity, 1);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 0);
    expect(cashEntries.map((row) => row.amount), [-10]);
    expect(cashEntries.single.referenceId, purchaseId);
    expect(stockEntries.map((row) => row.quantity), [1]);
    expect(await database.select(database.auditEntries).get(), hasLength(1));
    expect(
      (await ReceiptService(database).getReceiptData(receipt.id))?.isVoided,
      isFalse,
    );
  });

  test('customer collections require matching open credit sale and no overpay',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    await insertCustomer('customer-2');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );

    await expectLater(
      customerPayments.recordPayment(
        'customer-2',
        saleId,
        1,
        PaymentMethod.cash,
      ),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      customerPayments.recordPayment(
        'customer-1',
        saleId,
        10.01,
        PaymentMethod.cash,
      ),
      throwsA(isA<OverpaymentException>()),
    );
    await expectLater(
      customerPayments.recordPayment(
        'customer-1',
        null,
        1,
        PaymentMethod.cash,
      ),
      throwsA(isA<ValidationException>()),
    );

    expect(await database.select(database.customerPayments).get(), isEmpty);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), hasLength(1));

    await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5.555,
      PaymentMethod.cash,
    );
    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    expect(sale.amountReceived, 5.56);
    expect(sale.paymentStatus, PaymentStatus.partiallyPaid.index);
    expect(
        (await database.select(database.customerPayments).get()).single.amount,
        5.56);
    expect((await database.select(database.cashEntries).get()).single.amount,
        5.56);
  });

  test('customer deletion preserves linked financial and receipt history',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    await customerPayments.recordPayment(
      'customer-1',
      saleId,
      3,
      PaymentMethod.cash,
    );
    final saleCount = (await database.select(database.sales).get()).length;
    final itemCount = (await database.select(database.saleItems).get()).length;
    final paymentCount =
        (await database.select(database.customerPayments).get()).length;
    final receiptCount =
        (await database.select(database.receipts).get()).length;
    final cashCount =
        (await database.select(database.cashEntries).get()).length;
    final auditCount =
        (await database.select(database.auditEntries).get()).length;

    await expectLater(
      CustomerRepository(database).delete('customer-1'),
      throwsA(isA<ValidationException>()),
    );

    expect(await database.select(database.customers).get(), hasLength(1));
    expect(await database.select(database.sales).get(), hasLength(saleCount));
    expect(
        await database.select(database.saleItems).get(), hasLength(itemCount));
    expect(await database.select(database.customerPayments).get(),
        hasLength(paymentCount));
    expect(await database.select(database.receipts).get(),
        hasLength(receiptCount));
    expect(await database.select(database.cashEntries).get(),
        hasLength(cashCount));
    expect(await database.select(database.auditEntries).get(),
        hasLength(auditCount));
    final product = (await database.select(database.products).get()).single;
    expect(product.quantity, 9);
  });

  test('product deletion cannot cascade away sale and stock history', () async {
    await insertProduct();
    await sales.createCashSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
    );

    await expectLater(
      ProductRepository(database).delete('product-1'),
      throwsA(anything),
    );

    expect(await database.select(database.products).get(), hasLength(1));
    expect(await database.select(database.productVariants).get(), hasLength(1));
    expect(await database.select(database.sales).get(), hasLength(1));
    expect(await database.select(database.saleItems).get(), hasLength(1));
    expect(
        await database.select(database.stockTransactions).get(), hasLength(1));
    expect(await database.select(database.receipts).get(), hasLength(1));
    expect(await database.select(database.cashEntries).get(), hasLength(1));
    expect(await database.select(database.auditEntries).get(), hasLength(1));
    final product = (await database.select(database.products).get()).single;
    expect(product.quantity, 9);
  });

  test('category deletion preserves a referenced product', () async {
    final categories = CategoryRepository(database);
    await categories.create(
      CategoriesCompanion.insert(id: 'category-1', name: 'Accessories'),
    );
    await insertProduct();
    await (database.update(database.products)
          ..where((row) => row.id.equals('product-1')))
        .write(const ProductsCompanion(categoryId: Value('category-1')));

    await expectLater(categories.delete('category-1'), throwsA(anything));

    expect(await database.select(database.categories).get(), hasLength(1));
    final product = (await database.select(database.products).get()).single;
    expect(product.categoryId, 'category-1');
  });

  test('customer collection creates a linked receipt with normalized amount',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final bankAccountId = await insertBankAccount();
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5.555,
      PaymentMethod.bank,
      reference: 'counter-1',
      notes: 'Collection at counter',
      bankAccountId: bankAccountId,
    );

    final receipts = await database.select(database.receipts).get();
    final receipt = receipts.singleWhere(
      (row) => row.type == ReceiptType.customerPayment.index,
    );
    expect(receipt.transactionId, paymentId);
    expect(receipt.total, 5.56);
    expect(receipt.receiptNumber, startsWith('CP-'));

    final data = await ReceiptService(database).getReceiptData(receipt.id);
    expect(data?.type, ReceiptType.customerPayment);
    expect(data?.amountPaid, 5.56);
    expect(data?.partyLabel, 'Customer');
    expect(data?.partyName, 'Customer customer-1');
    expect(data?.paymentMethod, PaymentMethod.bank);
    expect(data?.notes, 'Collection at counter');
    expect(
      (await (database.select(database.customerPayments)
                ..where((row) => row.id.equals(paymentId)))
              .getSingle())
          .bankAccountId,
      bankAccountId,
    );
    expect(await database.select(database.cashEntries).get(), isEmpty);
  });

  test('credit-sale down payment gets its own receipt and payment cash link',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      5,
      null,
      method: PaymentMethod.cash,
    );

    final payment =
        (await database.select(database.customerPayments).get()).single;
    final receipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.type == ReceiptType.customerPayment.index);
    final cash = (await database.select(database.cashEntries).get()).single;

    expect(payment.saleId, saleId);
    expect(receipt.transactionId, payment.id);
    expect(receipt.total, 5);
    expect(cash.referenceId, payment.id);
  });

  test('customer collections reconcile receivables and cash flow reports',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      2,
      null,
      method: PaymentMethod.cash,
    );
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      3,
      PaymentMethod.cash,
    );
    final reports = ReportService(database);
    final start = DateTime(2000);
    final end = DateTime(2100);

    final receivables = await reports.getReportDetail(
      ReportType.customerReceivables,
      start,
      end,
    );
    final cash = await reports.getReportDetail(ReportType.cashFlow, start, end);
    expect(receivables.metrics.single.value, 5);
    expect(receivables.rows.single.amount, 5);
    expect(cash.metrics.map((metric) => metric.value), [5, 0, 5]);

    await customerPayments.voidPayment(paymentId);

    final afterVoid = await reports.getReportDetail(
      ReportType.customerReceivables,
      start,
      end,
    );
    final cashAfterVoid =
        await reports.getReportDetail(ReportType.cashFlow, start, end);
    expect(afterVoid.metrics.single.value, 8);
    expect(afterVoid.rows.single.amount, 8);
    expect(cashAfterVoid.metrics.map((metric) => metric.value), [5, 3, 2]);
    expect(
      await database.select(database.customerPayments).get(),
      hasLength(2),
    );
    expect(await database.select(database.receipts).get(), hasLength(3));
  });

  test('voiding a collection restores receivable and reverses cash once',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5,
      PaymentMethod.cash,
    );
    final receipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.transactionId == paymentId);

    final service = customerPayments;
    await (service as dynamic).voidPayment(paymentId);

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final payment = await database.customSelect(
      'SELECT is_voided FROM customer_payments WHERE id = ?',
      variables: [Variable.withString(paymentId)],
    ).getSingle();
    final cash = await database.select(database.cashEntries).get();
    final receiptData =
        await ReceiptService(database).getReceiptData(receipt.id);
    final history = await TransactionRepository(database).getAll(
      const TransactionFilter(
        types: {
          TransactionType.customerPayment,
          TransactionType.cashAdjustment,
        },
      ),
    );

    expect(sale.amountReceived, 0);
    expect(sale.paymentStatus, PaymentStatus.pending.index);
    expect(payment.data['is_voided'], 1);
    expect(cash.map((row) => row.amount), [5, -5]);
    expect(receiptData?.isVoided, isTrue);
    expect(history, hasLength(1));
    expect(history.single.type, TransactionType.customerPayment);
    expect(history.single.isVoided, isTrue);
    expect(
        await CustomerPaymentRepository(database)
            .getTotalReceived('customer-1'),
        0);
    expect(
        await database.select(database.customerPayments).get(), hasLength(1));

    await (service as dynamic).voidPayment(paymentId);
    expect(await database.select(database.cashEntries).get(), hasLength(2));
  });

  test('failed customer-payment audit rolls back receipt and sale collection',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    await database.customStatement('''
      CREATE TRIGGER reject_customer_payment_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.customerPayment.index}
      BEGIN SELECT RAISE(ABORT, 'injected customer-payment audit failure'); END
    ''');

    await expectLater(
      customerPayments.recordPayment(
        'customer-1',
        saleId,
        3,
        PaymentMethod.cash,
      ),
      throwsA(anything),
    );

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    expect(sale.amountReceived, 0);
    expect(sale.paymentStatus, PaymentStatus.pending.index);
    expect(await database.select(database.customerPayments).get(), isEmpty);
    expect(await database.select(database.receipts).get(), hasLength(1));
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await customerPayments.getCustomerBalance('customer-1'), 10);
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('failed customer-payment void audit rolls back sale and cash reversal',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5,
      PaymentMethod.cash,
    );
    await database.customStatement('''
      CREATE TRIGGER reject_customer_payment_void_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.customerPayment.index}
        AND NEW.action = ${AuditAction.void_.index}
      BEGIN SELECT RAISE(ABORT, 'injected customer-payment void audit failure'); END
    ''');

    await expectLater(
      customerPayments.voidPayment(paymentId),
      throwsA(anything),
    );

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final payment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    final receipts = await database.select(database.receipts).get();
    final paymentReceipt = receipts.singleWhere(
      (row) => row.transactionId == paymentId,
    );
    final cashEntries = await database.select(database.cashEntries).get();

    expect(sale.amountReceived, 5);
    expect(sale.paymentStatus, PaymentStatus.partiallyPaid.index);
    expect(payment.isVoided, isFalse);
    expect(await customerPayments.getCustomerBalance('customer-1'), 5);
    expect(cashEntries.map((row) => row.amount), [5]);
    expect(cashEntries.single.referenceId, paymentId);
    expect(receipts, hasLength(2));
    expect(await database.select(database.auditEntries).get(), hasLength(2));
    expect(
      (await ReceiptService(database).getReceiptData(paymentReceipt.id))
          ?.isVoided,
      isFalse,
    );
  });

  test('void normalizes legacy fractional payment to sale precision', () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 2, unitPrice: 10)],
      'customer-1',
      5,
      null,
      method: PaymentMethod.cash,
    );
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5.555,
      PaymentMethod.cash,
    );
    await (database.update(database.customerPayments)
          ..where((row) => row.id.equals(paymentId)))
        .write(const CustomerPaymentsCompanion(amount: Value(5.555)));

    await customerPayments.voidPayment(paymentId);

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    expect(sale.amountReceived, 5);
    expect(sale.paymentStatus, PaymentStatus.partiallyPaid.index);
  });

  test('void retains a legacy sub-cent payment as inactive history', () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final createdAt = DateTime.now();
    await database.into(database.customerPayments).insert(
          CustomerPaymentsCompanion.insert(
            id: 'legacy-subcent-payment',
            customerId: 'customer-1',
            saleId: Value(saleId),
            amount: 0.004,
            paymentMethod: PaymentMethod.cash.index,
            createdAt: createdAt,
          ),
        );

    await customerPayments.voidPayment('legacy-subcent-payment');

    final payment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals('legacy-subcent-payment')))
        .getSingle();
    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    expect(payment.amount, 0.004);
    expect(payment.isVoided, isTrue);
    expect(sale.amountReceived, 0);
    expect(
        await CustomerPaymentRepository(database)
            .getTotalReceived('customer-1'),
        0);
    expect(
        await database.select(database.customerPayments).get(), hasLength(1));
  });

  test('voiding a noncash collection does not affect the cash drawer',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final bankAccountId = await insertBankAccount();
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5,
      PaymentMethod.bank,
      bankAccountId: bankAccountId,
    );

    await customerPayments.voidPayment(paymentId);

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final payment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    expect(sale.amountReceived, 0);
    expect(payment.isVoided, isTrue);
    expect(await database.select(database.cashEntries).get(), isEmpty);
  });

  test('voiding a legacy down payment reverses its sale-linked cash history',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      5,
      null,
      method: PaymentMethod.cash,
    );
    final payment =
        (await database.select(database.customerPayments).get()).single;
    await (database.update(database.cashEntries)
          ..where((row) => row.referenceId.equals(payment.id)))
        .write(CashEntriesCompanion(referenceId: Value(saleId)));

    final service = customerPayments;
    await (service as dynamic).voidPayment(payment.id);

    final cash = await database.select(database.cashEntries).get();
    expect(cash.map((row) => row.amount), [5, -5]);
    expect(cash.fold<double>(0, (sum, row) => sum + row.amount), 0);
  });

  test('voiding a credit sale reverses collection cash but retains history',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5,
      PaymentMethod.cash,
    );

    await sales.voidSale(saleId);

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final payment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    final cashEntries = await database.select(database.cashEntries).get();
    final product = await (database.select(database.products)
          ..where((row) => row.id.equals('product-1')))
        .getSingle();

    expect(sale.isVoided, isTrue);
    expect(payment.saleId, saleId);
    expect(payment.isVoided, isTrue);
    expect(cashEntries.map((row) => row.amount), [5, -5]);
    expect(cashEntries.fold<double>(0, (sum, row) => sum + row.amount), 0);
    expect(product.quantity, 10);
    expect(await database.select(database.sales).get(), hasLength(1));
    expect(
        await database.select(database.customerPayments).get(), hasLength(1));
    final paymentReceipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.transactionId == paymentId);
    expect(
      (await ReceiptService(database).getReceiptData(paymentReceipt.id))
          ?.isVoided,
      isTrue,
    );
  });

  test(
      'voiding a sale after its collection is voided does not reverse cash twice',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5,
      PaymentMethod.cash,
    );

    await customerPayments.voidPayment(paymentId);
    await sales.voidSale(saleId);

    final cashEntries = await database.select(database.cashEntries).get();
    final payment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();

    expect(payment.isVoided, isTrue);
    expect(sale.isVoided, isTrue);
    expect(cashEntries.map((row) => row.amount), [5, -5]);
    expect(cashEntries.fold<double>(0, (sum, row) => sum + row.amount), 0);
  });

  test('voiding a sale first keeps later payment void calls idempotent',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final paymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5,
      PaymentMethod.cash,
    );

    await sales.voidSale(saleId);
    await customerPayments.voidPayment(paymentId);
    await customerPayments.voidPayment(paymentId);
    await sales.voidSale(saleId);

    final cashEntries = await database.select(database.cashEntries).get();
    final payment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final paymentReceipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.transactionId == paymentId);
    final product = await (database.select(database.products)
          ..where((row) => row.id.equals('product-1')))
        .getSingle();

    expect(payment.isVoided, isTrue);
    expect(sale.isVoided, isTrue);
    expect(await customerPayments.getCustomerBalance('customer-1'), 0);
    expect(cashEntries.map((row) => row.amount), [5, -5]);
    expect(cashEntries.fold<double>(0, (sum, row) => sum + row.amount), 0);
    expect(product.quantity, 10);
    expect(await database.select(database.sales).get(), hasLength(1));
    expect(
        await database.select(database.customerPayments).get(), hasLength(1));
    expect(await database.select(database.auditEntries).get(), hasLength(3));
    expect(
      (await ReceiptService(database).getReceiptData(paymentReceipt.id))
          ?.isVoided,
      isTrue,
    );
  });

  test('voiding a credit sale reverses its initial cash down payment once',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      5,
      null,
      method: PaymentMethod.cash,
    );
    final paymentId =
        (await database.select(database.customerPayments).get()).single.id;

    await sales.voidSale(saleId);
    await sales.voidSale(saleId);

    final sale = (await database.select(database.sales).get()).single;
    final payment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    final receipts = await database.select(database.receipts).get();
    final saleReceipt =
        receipts.singleWhere((row) => row.transactionId == saleId);
    final paymentReceipt =
        receipts.singleWhere((row) => row.transactionId == paymentId);
    final cashEntries = await database.select(database.cashEntries).get();
    final product = (await database.select(database.products).get()).single;

    expect(sale.isVoided, isTrue);
    expect(payment.isVoided, isTrue);
    expect(await customerPayments.getCustomerBalance('customer-1'), 0);
    expect(cashEntries.map((row) => row.amount), [5, -5]);
    expect(cashEntries.fold<double>(0, (sum, row) => sum + row.amount), 0);
    expect(product.quantity, 10);
    expect(receipts, hasLength(2));
    expect(await database.select(database.auditEntries).get(), hasLength(2));
    final receiptService = ReceiptService(database);
    expect(
      (await receiptService.getReceiptData(saleReceipt.id))?.isVoided,
      isTrue,
    );
    expect(
      (await receiptService.getReceiptData(paymentReceipt.id))?.isVoided,
      isTrue,
    );
  });

  test('voiding one of multiple cash collections preserves the remaining one',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final firstPaymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      3,
      PaymentMethod.cash,
    );
    final remainingPaymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      4,
      PaymentMethod.cash,
    );

    await customerPayments.voidPayment(firstPaymentId);

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final firstPayment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(firstPaymentId)))
        .getSingle();
    final remainingPayment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(remainingPaymentId)))
        .getSingle();
    final receipts = await database.select(database.receipts).get();
    final cashEntries = await database.select(database.cashEntries).get();
    final product = await (database.select(database.products)
          ..where((row) => row.id.equals('product-1')))
        .getSingle();
    final receiptService = ReceiptService(database);
    final firstReceipt = receipts.singleWhere(
      (row) => row.transactionId == firstPaymentId,
    );
    final remainingReceipt = receipts.singleWhere(
      (row) => row.transactionId == remainingPaymentId,
    );

    expect(firstPayment.isVoided, isTrue);
    expect(remainingPayment.isVoided, isFalse);
    expect(sale.amountReceived, 4);
    expect(sale.paymentStatus, PaymentStatus.partiallyPaid.index);
    expect(await customerPayments.getCustomerBalance('customer-1'), 6);
    expect(cashEntries.map((row) => row.amount), [3, 4, -3]);
    expect(cashEntries.fold<double>(0, (sum, row) => sum + row.amount), 4);
    expect(product.quantity, 9);
    expect(receipts, hasLength(3));
    expect(await database.select(database.auditEntries).get(), hasLength(4));
    expect(
      (await receiptService.getReceiptData(firstReceipt.id))?.isVoided,
      isTrue,
    );
    expect(
      (await receiptService.getReceiptData(remainingReceipt.id))?.isVoided,
      isFalse,
    );
  });

  test('voiding cash leaves a bank collection active and reverses only cash',
      () async {
    await insertProduct();
    await insertCustomer('customer-1');
    final saleId = await sales.createCreditSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      'customer-1',
      0,
      null,
    );
    final cashPaymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      4,
      PaymentMethod.cash,
    );
    final bankAccountId = await insertBankAccount();
    final bankPaymentId = await customerPayments.recordPayment(
      'customer-1',
      saleId,
      5,
      PaymentMethod.bank,
      bankAccountId: bankAccountId,
    );

    await customerPayments.voidPayment(cashPaymentId);

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final cashPayment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(cashPaymentId)))
        .getSingle();
    final bankPayment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(bankPaymentId)))
        .getSingle();
    final receipts = await database.select(database.receipts).get();
    final cashEntries = await database.select(database.cashEntries).get();
    final receiptService = ReceiptService(database);
    final cashReceipt = receipts.singleWhere(
      (row) => row.transactionId == cashPaymentId,
    );
    final bankReceipt = receipts.singleWhere(
      (row) => row.transactionId == bankPaymentId,
    );

    expect(cashPayment.isVoided, isTrue);
    expect(bankPayment.isVoided, isFalse);
    expect(bankPayment.paymentMethod, PaymentMethod.bank.index);
    expect(bankPayment.bankAccountId, bankAccountId);
    expect(sale.amountReceived, 5);
    expect(sale.paymentStatus, PaymentStatus.partiallyPaid.index);
    expect(await customerPayments.getCustomerBalance('customer-1'), 5);
    expect(cashEntries.map((row) => row.amount), [4, -4]);
    expect(cashEntries.fold<double>(0, (sum, row) => sum + row.amount), 0);
    expect(receipts, hasLength(3));
    expect(await database.select(database.auditEntries).get(), hasLength(4));
    expect(
      (await receiptService.getReceiptData(cashReceipt.id))?.isVoided,
      isTrue,
    );
    expect(
      (await receiptService.getReceiptData(bankReceipt.id))?.isVoided,
      isFalse,
    );
  });

  test('supplier collections cannot exceed outstanding purchase balance',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );

    await expectLater(
      supplierPayments.recordPayment(
        'supplier-1',
        10.01,
        PaymentMethod.cash,
      ),
      throwsA(isA<OverpaymentException>()),
    );
    expect(await database.select(database.supplierPayments).get(), isEmpty);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 10);

    await supplierPayments.recordPayment(
      'supplier-1',
      5.555,
      PaymentMethod.cash,
    );
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 4.44);
    final cash = await database.select(database.cashEntries).get();
    expect(cash, hasLength(1));
    expect(cash.single.amount, -5.56);
    expect(cash.single.referenceId, isNot(purchaseId));
  });

  test('supplier payment void restores balance and reverses cash once',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    final paymentId = await supplierPayments.recordPayment(
      'supplier-1',
      5,
      PaymentMethod.cash,
    );

    expect(await supplierPayments.getSupplierBalance('supplier-1'), 5);
    await supplierPayments.voidPayment(paymentId);
    await supplierPayments.voidPayment(paymentId);

    expect(await supplierPayments.getSupplierBalance('supplier-1'), 10);
    final payment = await (database.select(database.supplierPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    expect(payment.isVoided, isTrue);
    final cashEntries = await database.select(database.cashEntries).get();
    expect(cashEntries, hasLength(2));
    expect(
      cashEntries.where((entry) => entry.referenceId == paymentId).length,
      2,
    );
    expect(cashEntries.fold<double>(0, (sum, entry) => sum + entry.amount), 0);
    final receipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.transactionId == paymentId);
    expect(
      (await ReceiptService(database).getReceiptData(receipt.id))?.isVoided,
      isTrue,
    );
    expect(
      (await database.select(database.auditEntries).get())
          .where((entry) => entry.entityId == paymentId)
          .length,
      2,
    );
  });

  test('failed supplier-payment audit rolls back receipt and cash creation',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    await database.customStatement('''
      CREATE TRIGGER reject_supplier_payment_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.supplierPayment.index}
      BEGIN SELECT RAISE(ABORT, 'injected supplier-payment audit failure'); END
    ''');

    await expectLater(
      supplierPayments.recordPayment('supplier-1', 3, PaymentMethod.cash),
      throwsA(anything),
    );

    expect(await database.select(database.supplierPayments).get(), isEmpty);
    expect(await database.select(database.receipts).get(), hasLength(1));
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 10);
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('failed supplier-payment void audit rolls back state and cash reversal',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    final paymentId = await supplierPayments.recordPayment(
      'supplier-1',
      5,
      PaymentMethod.cash,
    );
    await database.customStatement('''
      CREATE TRIGGER reject_supplier_payment_void_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.supplierPayment.index}
        AND NEW.action = ${AuditAction.void_.index}
      BEGIN SELECT RAISE(ABORT, 'injected supplier-payment void audit failure'); END
    ''');

    await expectLater(
      supplierPayments.voidPayment(paymentId),
      throwsA(anything),
    );

    final payment = await (database.select(database.supplierPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();
    final receipt = (await database.select(database.receipts).get())
        .singleWhere((row) => row.transactionId == paymentId);
    final cashEntries = await database.select(database.cashEntries).get();
    expect(payment.isVoided, isFalse);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 5);
    expect(cashEntries.map((row) => row.amount), [-5]);
    expect(cashEntries.single.referenceId, paymentId);
    expect(await database.select(database.auditEntries).get(), hasLength(2));
    expect(
      (await ReceiptService(database).getReceiptData(receipt.id))?.isVoided,
      isFalse,
    );
  });

  test('voiding one of multiple supplier payments preserves the remaining one',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    final firstPaymentId = await supplierPayments.recordPayment(
      'supplier-1',
      3,
      PaymentMethod.cash,
    );
    final remainingPaymentId = await supplierPayments.recordPayment(
      'supplier-1',
      4,
      PaymentMethod.cash,
    );

    await supplierPayments.voidPayment(firstPaymentId);

    final purchase = await (database.select(database.purchases)
          ..where((row) => row.id.equals(purchaseId)))
        .getSingle();
    final firstPayment = await (database.select(database.supplierPayments)
          ..where((row) => row.id.equals(firstPaymentId)))
        .getSingle();
    final remainingPayment = await (database.select(database.supplierPayments)
          ..where((row) => row.id.equals(remainingPaymentId)))
        .getSingle();
    final receipts = await database.select(database.receipts).get();
    final cashEntries = await database.select(database.cashEntries).get();
    final product = await (database.select(database.products)
          ..where((row) => row.id.equals('product-1')))
        .getSingle();
    final receiptService = ReceiptService(database);
    final firstReceipt = receipts.singleWhere(
      (row) => row.transactionId == firstPaymentId,
    );
    final remainingReceipt = receipts.singleWhere(
      (row) => row.transactionId == remainingPaymentId,
    );

    expect(firstPayment.isVoided, isTrue);
    expect(remainingPayment.isVoided, isFalse);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 6);
    expect(
      cashEntries
          .where((row) => row.referenceId == firstPaymentId)
          .map((row) => row.amount),
      [-3, 3],
    );
    expect(
      cashEntries
          .where((row) => row.referenceId == remainingPaymentId)
          .map((row) => row.amount),
      [-4],
    );
    expect(cashEntries.fold<double>(0, (sum, row) => sum + row.amount), -4);
    expect(purchase.isVoided, isFalse);
    expect(product.quantity, 1);
    expect(receipts, hasLength(3));
    expect(await database.select(database.auditEntries).get(), hasLength(4));
    expect(
      (await receiptService.getReceiptData(firstReceipt.id))?.isVoided,
      isTrue,
    );
    expect(
      (await receiptService.getReceiptData(remainingReceipt.id))?.isVoided,
      isFalse,
    );
  });

  test('voiding a bank supplier payment preserves active cash and its ledger',
      () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    final cashPaymentId = await supplierPayments.recordPayment(
      'supplier-1',
      3,
      PaymentMethod.cash,
    );
    final bankAccountId = await insertBankAccount();
    final bankPaymentId = await supplierPayments.recordPayment(
      'supplier-1',
      4,
      PaymentMethod.bank,
      bankAccountId: bankAccountId,
    );

    await supplierPayments.voidPayment(bankPaymentId);

    final purchase = await (database.select(database.purchases)
          ..where((row) => row.id.equals(purchaseId)))
        .getSingle();
    final cashPayment = await (database.select(database.supplierPayments)
          ..where((row) => row.id.equals(cashPaymentId)))
        .getSingle();
    final bankPayment = await (database.select(database.supplierPayments)
          ..where((row) => row.id.equals(bankPaymentId)))
        .getSingle();
    final receipts = await database.select(database.receipts).get();
    final cashEntries = await database.select(database.cashEntries).get();
    final receiptService = ReceiptService(database);
    final cashReceipt = receipts.singleWhere(
      (row) => row.transactionId == cashPaymentId,
    );
    final bankReceipt = receipts.singleWhere(
      (row) => row.transactionId == bankPaymentId,
    );

    expect(cashPayment.isVoided, isFalse);
    expect(bankPayment.isVoided, isTrue);
    expect(bankPayment.paymentMethod, PaymentMethod.bank.index);
    expect(bankPayment.bankAccountId, bankAccountId);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 7);
    expect(cashEntries.map((row) => row.amount), [-3]);
    expect(cashEntries.single.referenceId, cashPaymentId);
    expect(receipts, hasLength(3));
    expect(await database.select(database.auditEntries).get(), hasLength(4));
    expect(purchase.isVoided, isFalse);
    expect(
      (await receiptService.getReceiptData(cashReceipt.id))?.isVoided,
      isFalse,
    );
    expect(
      (await receiptService.getReceiptData(bankReceipt.id))?.isVoided,
      isTrue,
    );
  });

  test('voiding a noncash supplier payment does not change cash', () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    final paymentId = await supplierPayments.recordPayment(
      'supplier-1',
      5,
      PaymentMethod.other,
    );

    await supplierPayments.voidPayment(paymentId);

    expect(await supplierPayments.getSupplierBalance('supplier-1'), 10);
    expect(await database.select(database.cashEntries).get(), isEmpty);
  });

  test('purchase void cannot make supplier balance negative', () async {
    await insertProduct(quantity: 0);
    await insertSupplier('supplier-1');
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    await supplierPayments.recordPayment(
      'supplier-1',
      5,
      PaymentMethod.cash,
    );

    await expectLater(
      purchases.voidPurchase(purchaseId),
      throwsA(isA<ValidationException>()),
    );

    final purchase = (await database.select(database.purchases).get()).single;
    final product = (await database.select(database.products).get()).single;
    expect(purchase.isVoided, isFalse);
    expect(product.quantity, 1);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 5);
    expect((await database.select(database.cashEntries).get()), hasLength(1));
  });

  test('expenses and payments reject non-finite or sub-cent amounts', () async {
    for (final amount in [0.0, -1.0, double.nan, double.infinity, 0.004]) {
      await expectLater(
        expenses.recordExpense(
          ExpenseCategory.other,
          amount,
          'Test expense',
          PaymentMethod.cash,
        ),
        throwsA(isA<InvalidAmountException>()),
      );
      await expectLater(
        supplierPayments.recordPayment(
          'supplier-1',
          amount,
          PaymentMethod.cash,
        ),
        throwsA(isA<InvalidAmountException>()),
      );
    }
    expect(await database.select(database.expenses).get(), isEmpty);
    expect(await database.select(database.supplierPayments).get(), isEmpty);
  });

  test('expense service rejects a blank purpose before writing', () async {
    for (final description in ['', '   ', '\n\t']) {
      await expectLater(
        expenses.recordExpense(
          ExpenseCategory.other,
          5,
          description,
          PaymentMethod.cash,
        ),
        throwsA(isA<ValidationException>()),
      );
    }

    expect(await database.select(database.expenses).get(), isEmpty);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('expense service trims the saved purpose', () async {
    final expenseId = await expenses.recordExpense(
      ExpenseCategory.rent,
      25,
      '  Shop rent  ',
      PaymentMethod.cash,
    );

    final expense = await (database.select(database.expenses)
          ..where((row) => row.id.equals(expenseId)))
        .getSingle();
    final cash = (await database.select(database.cashEntries).get()).single;
    expect(expense.description, 'Shop rent');
    expect(cash.description, 'Expense: Shop rent');
  });

  test('expense record and cash ledger use the same rounded amount', () async {
    await expenses.recordExpense(
      ExpenseCategory.other,
      5.555,
      'Test expense',
      PaymentMethod.cash,
    );

    final expense = (await database.select(database.expenses).get()).single;
    final cash = (await database.select(database.cashEntries).get()).single;
    expect(expense.amount, 5.56);
    expect(cash.amount, -5.56);
    expect(cash.referenceId, expense.id);
  });

  test('voiding a cash expense reverses the drawer once and keeps history',
      () async {
    final expenseId = await expenses.recordExpense(
      ExpenseCategory.rent,
      25,
      'Shop rent',
      PaymentMethod.cash,
    );

    await expenses.voidExpense(expenseId);
    await expenses.voidExpense(expenseId);

    final expense = await (database.select(database.expenses)
          ..where((row) => row.id.equals(expenseId)))
        .getSingle();
    final cashEntries = await database.select(database.cashEntries).get();
    final audits = await database.select(database.auditEntries).get();
    expect(expense.isVoided, isTrue);
    expect(cashEntries.map((entry) => entry.amount), [-25, 25]);
    expect(
        cashEntries.map((entry) => entry.referenceId), [expenseId, expenseId]);
    expect(audits, hasLength(2));
  });

  test('voiding a bank expense preserves attribution without cash movement',
      () async {
    final bankAccountId = await insertBankAccount();
    final expenseId = await expenses.recordExpense(
      ExpenseCategory.utilities,
      12,
      'Internet bill',
      PaymentMethod.bank,
      bankAccountId: bankAccountId,
    );

    await expenses.voidExpense(expenseId);

    final expense = await (database.select(database.expenses)
          ..where((row) => row.id.equals(expenseId)))
        .getSingle();
    expect(expense.isVoided, isTrue);
    expect(expense.bankAccountId, bankAccountId);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), hasLength(2));
  });

  test('voided cash expense reconciles expense and cash flow reports',
      () async {
    final expenseId = await expenses.recordExpense(
      ExpenseCategory.rent,
      25,
      'Shop rent',
      PaymentMethod.cash,
    );
    await expenses.voidExpense(expenseId);
    final reports = ReportService(database);
    final start = DateTime(2000);
    final end = DateTime(2100);

    final expenseReport = await reports.getReportDetail(
      ReportType.expenses,
      start,
      end,
    );
    final cashReport = await reports.getReportDetail(
      ReportType.cashFlow,
      start,
      end,
    );

    expect(expenseReport.metrics.single.value, 0);
    expect(expenseReport.rows, isEmpty);
    expect(cashReport.metrics.map((metric) => metric.value), [25, 25, 0]);
    expect(cashReport.rows.map((row) => row.amount).toSet(), {-25.0, 25.0});
    expect(await database.select(database.expenses).get(), hasLength(1));
    expect(await database.select(database.cashEntries).get(), hasLength(2));
  });

  test('voided purchase and supplier payment reconcile balance and reports',
      () async {
    await insertProduct();
    await insertSupplier('supplier-1');
    final purchaseId = await purchases.createPurchase(
      'supplier-1',
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
      PaymentStatus.partiallyPaid,
      amountPaid: 3,
    );
    final paymentId = await supplierPayments.recordPayment(
      'supplier-1',
      2,
      PaymentMethod.cash,
    );

    expect(await supplierPayments.getSupplierBalance('supplier-1'), 5);
    await supplierPayments.voidPayment(paymentId);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 7);
    await purchases.voidPurchase(purchaseId);

    final purchaseReport = await ReportService(database).getReportDetail(
      ReportType.dailyPurchases,
      DateTime(2000),
      DateTime(2100),
    );
    final cashReport = await ReportService(database).getReportDetail(
      ReportType.cashFlow,
      DateTime(2000),
      DateTime(2100),
    );
    final purchase = await (database.select(database.purchases)
          ..where((row) => row.id.equals(purchaseId)))
        .getSingle();
    final payment = await (database.select(database.supplierPayments)
          ..where((row) => row.id.equals(paymentId)))
        .getSingle();

    expect(purchase.isVoided, isTrue);
    expect(payment.isVoided, isTrue);
    expect(await supplierPayments.getSupplierBalance('supplier-1'), 0);
    expect(purchaseReport.metrics.single.value, 0);
    expect(purchaseReport.rows, isEmpty);
    expect(cashReport.metrics.map((metric) => metric.value), [5, 5, 0]);
    expect(cashReport.rows.map((row) => row.amount).toSet(),
        {-3.0, -2.0, 2.0, 3.0});
    expect(await database.select(database.cashEntries).get(), hasLength(4));
    expect(
        await database.select(database.stockTransactions).get(), hasLength(2));
    expect(await database.select(database.receipts).get(), hasLength(2));
    expect(await database.select(database.auditEntries).get(), hasLength(4));
  });

  test('voided cash sale reconciles sales, cash flow, and stock history',
      () async {
    await insertProduct();
    final saleId = await sales.createCashSale(
      const [LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10)],
      PaymentMethod.cash,
    );
    await sales.voidSale(saleId);
    final reports = ReportService(database);

    final salesReport = await reports.getReportDetail(
      ReportType.dailySales,
      DateTime(2000),
      DateTime(2100),
    );
    final cashReport = await reports.getReportDetail(
      ReportType.cashFlow,
      DateTime(2000),
      DateTime(2100),
    );
    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    final product = (await database.select(database.products).get()).single;

    expect(sale.isVoided, isTrue);
    expect(salesReport.metrics.single.value, 0);
    expect(salesReport.rows, isEmpty);
    expect(cashReport.metrics.map((metric) => metric.value), [10, 10, 0]);
    expect(cashReport.rows.map((row) => row.amount).toSet(), {-10.0, 10.0});
    expect(product.quantity, 10);
    expect(await database.select(database.cashEntries).get(), hasLength(2));
    expect(
        await database.select(database.stockTransactions).get(), hasLength(2));
    expect(await database.select(database.receipts).get(), hasLength(1));
    expect(await database.select(database.auditEntries).get(), hasLength(2));
  });

  test('failed expense audit rolls back expense and cash writes', () async {
    await database.customStatement('''
      CREATE TRIGGER reject_expense_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.expense.index}
      BEGIN SELECT RAISE(ABORT, 'audit unavailable'); END
    ''');

    await expectLater(
      expenses.recordExpense(
        ExpenseCategory.rent,
        25,
        'Shop rent',
        PaymentMethod.cash,
      ),
      throwsA(anything),
    );

    expect(await database.select(database.expenses).get(), isEmpty);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('failed expense void audit rolls back void and cash reversal', () async {
    final expenseId = await expenses.recordExpense(
      ExpenseCategory.rent,
      25,
      'Shop rent',
      PaymentMethod.cash,
    );
    final auditCountBefore =
        (await database.select(database.auditEntries).get()).length;
    await database.customStatement('''
      CREATE TRIGGER reject_expense_void_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.expense.index}
        AND NEW.action = ${AuditAction.void_.index}
      BEGIN SELECT RAISE(ABORT, 'audit unavailable'); END
    ''');

    await expectLater(expenses.voidExpense(expenseId), throwsA(anything));

    final expense = await (database.select(database.expenses)
          ..where((row) => row.id.equals(expenseId)))
        .getSingle();
    final cashEntries = await database.select(database.cashEntries).get();
    expect(expense.isVoided, isFalse);
    expect(cashEntries, hasLength(1));
    expect(cashEntries.single.amount, -25);
    expect(cashEntries.single.referenceId, expenseId);
    expect(await database.select(database.auditEntries).get(),
        hasLength(auditCountBefore));
  });

  test('bank and card methods persist without creating physical cash entries',
      () async {
    await insertProduct(quantity: 20);
    await insertSupplier('supplier-1');
    await insertCustomer('customer-1');
    const items = [
      LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10),
    ];

    final cardMethods =
        PaymentMethod.values.where((method) => method.name == 'creditCard');
    expect(cardMethods, hasLength(1));
    final creditCard = cardMethods.single;
    final bankAccountId = await insertBankAccount();

    final cashSaleId = await sales.createCashSale(items, creditCard);
    final bankPurchaseId = await purchases.createPurchase(
      'supplier-1',
      items,
      PaymentMethod.bank,
      PaymentStatus.paid,
      amountPaid: 10,
      bankAccountId: bankAccountId,
    );
    final creditSaleId = await sales.createCreditSale(
      items,
      'customer-1',
      0,
      null,
    );
    final customerPaymentId = await customerPayments.recordPayment(
      'customer-1',
      creditSaleId,
      5,
      creditCard,
    );
    final pendingPurchaseId = await purchases.createPurchase(
      'supplier-1',
      items,
      PaymentMethod.cash,
      PaymentStatus.pending,
    );
    await supplierPayments.recordPayment(
      'supplier-1',
      5,
      PaymentMethod.bank,
      bankAccountId: bankAccountId,
    );
    await expenses.recordExpense(
      ExpenseCategory.other,
      5,
      'Card-paid test expense',
      creditCard,
    );
    final bankExpenseId = await expenses.recordExpense(
      ExpenseCategory.other,
      5,
      'Bank-paid test expense',
      PaymentMethod.bank,
      bankAccountId: bankAccountId,
    );

    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(cashSaleId)))
        .getSingle();
    final purchase = await (database.select(database.purchases)
          ..where((row) => row.id.equals(bankPurchaseId)))
        .getSingle();
    final customerPayment = await (database.select(database.customerPayments)
          ..where((row) => row.id.equals(customerPaymentId)))
        .getSingle();
    final supplierPayment =
        (await database.select(database.supplierPayments).get()).single;
    final expense = (await database.select(database.expenses).get())
        .singleWhere((row) => row.paymentMethod == creditCard.index);
    final bankExpense = await (database.select(database.expenses)
          ..where((row) => row.id.equals(bankExpenseId)))
        .getSingle();

    expect(sale.paymentMethod, 3);
    expect(purchase.paymentMethod, PaymentMethod.bank.index);
    expect(customerPayment.paymentMethod, 3);
    expect(purchase.bankAccountId, bankAccountId);
    expect(supplierPayment.paymentMethod, PaymentMethod.bank.index);
    expect(supplierPayment.bankAccountId, bankAccountId);
    expect(expense.paymentMethod, 3);
    expect(bankExpense.bankAccountId, bankAccountId);
    expect(bankExpense.paymentMethod, PaymentMethod.bank.index);
    expect(await database.select(database.cashEntries).get(), isEmpty);

    final transactions = TransactionRepository(database);
    final pendingSale = (await transactions.getAll(
      const TransactionFilter(types: {TransactionType.sale}),
    ))
        .singleWhere((record) => record.id == creditSaleId);
    final pendingPurchase = (await transactions.getAll(
      const TransactionFilter(types: {TransactionType.purchase}),
    ))
        .singleWhere((record) => record.id == pendingPurchaseId);
    expect(pendingSale.paymentMethod, isNull);
    expect(pendingPurchase.paymentMethod, isNull);
  });
}
