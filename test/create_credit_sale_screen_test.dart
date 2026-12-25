import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/customers/providers/customer_providers.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/sales/presentation/create_credit_sale_screen.dart';
import 'package:wm_app/services/sale_service.dart';

void main() {
  late AppDatabase database;
  late Product product;
  late ProductVariant variant;
  late Customer customer;
  late _RecordingCreditSaleService sales;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    final now = DateTime(2026, 10, 27);
    product = Product(
      id: 'phone-1',
      name: 'Galaxy A55',
      productType: 'mobile_phone',
      brand: 'Samsung',
      model: 'A55',
      sku: 'A55-BASE',
      barcode: 'BASE-BAR',
      purchasePrice: 100,
      sellingPrice: 140,
      quantity: 8,
      minStock: 1,
      supplierId: null,
      imagePath: null,
      notes: null,
      createdAt: now,
      updatedAt: now,
    );
    variant = ProductVariant(
      id: 'variant-navy',
      productId: product.id,
      ram: '8 GB',
      storage: '256 GB',
      color: 'Navy',
      sku: 'A55-8-256-NAVY',
      purchasePrice: 110,
      sellingPrice: 150,
      quantity: 3,
      minStock: 1,
      isDefault: false,
      createdAt: now,
      updatedAt: now,
    );
    customer = Customer(
      id: 'customer-1',
      name: 'Ayesha Khan',
      phone: '03001234567',
      address: null,
      notes: null,
      createdAt: now,
    );
    sales = _RecordingCreditSaleService(database);
  });

  tearDown(() => database.close());

  Widget app() => ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          saleServiceProvider.overrideWithValue(sales),
          productListProvider.overrideWith((ref) async => [product]),
          productVariantsProvider(product.id)
              .overrideWith((ref) async => [variant]),
          customerAccountsProvider.overrideWith((ref) => Stream.value([
                CustomerAccount(
                  customer: customer,
                  totalPurchases: 0,
                  totalPaid: 0,
                  activeCreditSales: 0,
                  overdueAmount: 0,
                ),
              ])),
          customerCurrencyProvider.overrideWith((ref) async => 'PKR'),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreateCreditSaleScreen(),
                    ),
                  ),
                  child: const Text('Open credit sale'),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> openSale(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Open credit sale'));
    await tester.pumpAndSettle();
  }

  Future<void> addLine(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('stock-product-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(product.name).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stock-variant-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Navy').last);
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('sale-line-quantity')));
    await tester.enterText(
      find.byKey(const ValueKey('sale-line-quantity')),
      '2',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('sale-add-line')));
    await tester.tap(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
  }

  testWidgets('submits selected customer, variant, payment and due date',
      (tester) async {
    await openSale(tester);
    await tester.tap(find.byKey(const ValueKey('credit-customer-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ayesha Khan').last);
    await tester.pumpAndSettle();
    await addLine(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('credit-discount')));
    await tester.enterText(
      find.byKey(const ValueKey('credit-discount')),
      '20',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('credit-amount-received')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('credit-amount-received')),
      '120',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('credit-payment-method')),
    );
    await tester.tap(find.byKey(const ValueKey('credit-payment-method')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('credit-due-date')));
    await tester.tap(find.byKey(const ValueKey('credit-due-date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('confirm-credit-sale')));
    await tester.tap(find.byKey(const ValueKey('confirm-credit-sale')));
    await tester.pumpAndSettle();

    expect(sales.calls, hasLength(1));
    final call = sales.calls.single;
    expect(call.customerId, customer.id);
    expect(call.items.single.productId, product.id);
    expect(call.items.single.variantId, variant.id);
    expect(call.items.single.quantity, 2);
    expect(call.amountReceived, 120);
    expect(call.discount, 20);
    expect(call.method, PaymentMethod.other);
    expect(call.dueDate, isNotNull);
  });

  testWidgets('rejects received amount above the sale total', (tester) async {
    await openSale(tester);
    await tester.tap(find.byKey(const ValueKey('credit-customer-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ayesha Khan').last);
    await tester.pumpAndSettle();
    await addLine(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('credit-amount-received')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('credit-amount-received')),
      '301',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('confirm-credit-sale')));
    await tester.tap(find.byKey(const ValueKey('confirm-credit-sale')));
    await tester.pumpAndSettle();

    expect(find.text('Received amount cannot exceed the sale total.'),
        findsOneWidget);
    expect(sales.calls, isEmpty);
  });
}

class _CreditSaleCall {
  const _CreditSaleCall({
    required this.items,
    required this.customerId,
    required this.amountReceived,
    required this.dueDate,
    required this.method,
    required this.discount,
    required this.notes,
    required this.bankAccountId,
  });

  final List<LineItemInput> items;
  final String customerId;
  final double amountReceived;
  final DateTime? dueDate;
  final PaymentMethod method;
  final double discount;
  final String? notes;
  final String? bankAccountId;
}

class _RecordingCreditSaleService extends SaleService {
  _RecordingCreditSaleService(super._db);

  final calls = <_CreditSaleCall>[];

  @override
  Future<String> createCreditSale(
    List<LineItemInput> items,
    String customerId,
    double amountReceived,
    DateTime? dueDate, {
    PaymentMethod method = PaymentMethod.cash,
    double discount = 0,
    String? notes,
    String? bankAccountId,
  }) async {
    calls.add(_CreditSaleCall(
      items: List.unmodifiable(items),
      customerId: customerId,
      amountReceived: amountReceived,
      dueDate: dueDate,
      method: method,
      discount: discount,
      notes: notes,
      bankAccountId: bankAccountId,
    ));
    return 'sale-1';
  }
}
