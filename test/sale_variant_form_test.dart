import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/sales/presentation/create_sale_screen.dart';
import 'package:wm_app/services/sale_service.dart';

const _navyLabel = '8 GB · 256 GB · Navy · SKU A55-8-256-NAVY';

void main() {
  late AppDatabase database;
  late Product product;
  late ProductVariant defaultVariant;
  late ProductVariant navyVariant;
  late _RecordingSaleService sales;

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
    defaultVariant = ProductVariant(
      id: 'default:phone-1',
      productId: product.id,
      purchasePrice: 100,
      sellingPrice: 140,
      quantity: 5,
      minStock: 1,
      isDefault: true,
      createdAt: now,
      updatedAt: now,
    );
    navyVariant = ProductVariant(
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
    sales = _RecordingSaleService(database);
  });

  tearDown(() => database.close());

  Widget app() => ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          saleServiceProvider.overrideWithValue(sales),
          productListProvider.overrideWith((ref) async => [product]),
          productVariantsProvider(product.id)
              .overrideWith((ref) async => [defaultVariant, navyVariant]),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreateSaleScreen(),
                    ),
                  ),
                  child: const Text('Open sale'),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> openSale(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Open sale'));
    await tester.pumpAndSettle();
  }

  Future<void> addNavyLine(WidgetTester tester, {String quantity = '2'}) async {
    await tester.tap(find.byKey(const ValueKey('stock-product-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(product.name).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stock-variant-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_navyLabel).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('sale-line-quantity')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('sale-line-quantity')),
      quantity,
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
  }

  testWidgets('cash sale sends the selected variant and selling-price default',
      (tester) async {
    await openSale(tester);
    await addNavyLine(tester);

    expect(find.textContaining(_navyLabel), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('subtotal-amount'))).data,
      'PKR 300.00',
    );
    expect(find.text('Purchase price: 110.00'), findsNothing);
    await tester.ensureVisible(find.text('Confirm Sale'));
    await tester.tap(find.text('Confirm Sale'));
    await tester.pumpAndSettle();

    expect(sales.calls, hasLength(1));
    expect(sales.calls.single.method, PaymentMethod.cash);
    expect(sales.calls.single.items, hasLength(1));
    expect(sales.calls.single.items.single.productId, product.id);
    expect(sales.calls.single.items.single.variantId, navyVariant.id);
    expect(sales.calls.single.items.single.quantity, 2);
    expect(sales.calls.single.items.single.unitPrice, 150);
  });

  testWidgets('sale can be recorded with a credit card', (tester) async {
    await openSale(tester);
    await addNavyLine(tester);

    final methodField = find.byKey(const ValueKey('sale-payment-method'));
    expect(methodField, findsOneWidget);
    await tester.ensureVisible(methodField);
    await tester.tap(methodField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Credit Card').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const ValueKey('confirm-sale')));
    await tester.tap(find.byKey(const ValueKey('confirm-sale')));
    await tester.pumpAndSettle();

    expect(sales.calls.single.method.name, 'creditCard');
  });

  testWidgets('cash sale applies a validated discount to the total',
      (tester) async {
    await openSale(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('sale-discount')));
    await tester.enterText(
      find.byKey(const ValueKey('sale-discount')),
      '20',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('sale-notes')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('sale-notes')),
      'Counter sale',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('total-amount'))).data,
      'PKR 280.00',
    );
    await tester.ensureVisible(find.text('Confirm Sale'));
    await tester.tap(find.text('Confirm Sale'));
    await tester.pumpAndSettle();

    expect(sales.calls.single.discount, 20);
    expect(sales.calls.single.notes, 'Counter sale');
  });

  testWidgets('cash sale disables repeat submission while saving',
      (tester) async {
    sales.completion = Completer<String>();
    await openSale(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(find.text('Confirm Sale'));
    await tester.tap(find.text('Confirm Sale'));
    await tester.pump();

    expect(find.text('Saving…'), findsOneWidget);
    expect(sales.calls, hasLength(1));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('confirm-sale')))
          .onPressed,
      isNull,
    );

    sales.completion!.complete('sale-1');
    await tester.pumpAndSettle();
    expect(sales.calls, hasLength(1));
  });

  testWidgets('empty cart cannot be submitted', (tester) async {
    await openSale(tester);
    await tester.ensureVisible(find.text('Confirm Sale'));
    await tester.tap(find.text('Confirm Sale'));
    await tester.pumpAndSettle();

    expect(find.text('Add at least one sale item.'), findsOneWidget);
    expect(sales.calls, isEmpty);
  });

  testWidgets('multiple variants can be added and one removed before submit',
      (tester) async {
    await openSale(tester);
    await addNavyLine(tester);

    await tester.ensureVisible(
      find.byKey(const ValueKey('stock-product-selector')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stock-product-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(product.name).last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('sale-line-remove-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('sale-line-remove-1')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('subtotal-amount'))).data,
      'PKR 440.00',
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('sale-line-remove-0')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sale-line-remove-0')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('subtotal-amount'))).data,
      'PKR 140.00',
    );

    await tester.ensureVisible(find.text('Confirm Sale'));
    await tester.tap(find.text('Confirm Sale'));
    await tester.pumpAndSettle();
    expect(sales.calls, hasLength(1));
    expect(sales.calls.single.items, hasLength(1));
    expect(sales.calls.single.items.single.variantId, defaultVariant.id);
  });

  testWidgets('sale line rejects a non-positive quantity before adding',
      (tester) async {
    await openSale(tester);
    await tester.tap(find.byKey(const ValueKey('stock-product-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(product.name).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('sale-line-quantity')),
      '0',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();

    expect(
        find.text('Enter a valid quantity greater than zero.'), findsOneWidget);
    expect(sales.calls, isEmpty);
  });

  testWidgets('sale line rejects a non-positive selling price before adding',
      (tester) async {
    await openSale(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('stock-product-selector')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stock-product-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(product.name).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('sale-line-unit-price')),
      '0',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a valid selling price greater than zero.'),
      findsOneWidget,
    );
    expect(sales.calls, isEmpty);
  });

  testWidgets('sale rejects a discount greater than subtotal', (tester) async {
    await openSale(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('sale-discount')));
    await tester.enterText(find.byKey(const ValueKey('sale-discount')), '301');
    await tester.ensureVisible(find.text('Confirm Sale'));
    await tester.tap(find.text('Confirm Sale'));
    await tester.pumpAndSettle();

    expect(find.text('Discount must be less than subtotal.'), findsOneWidget);
    expect(sales.calls, isEmpty);
  });

  testWidgets('cash sale service error keeps the selected line available',
      (tester) async {
    sales.failure = const ValidationException('Sale blocked');
    await openSale(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(find.text('Confirm Sale'));
    await tester.tap(find.text('Confirm Sale'));
    await tester.pumpAndSettle();

    expect(find.text('Sale blocked'), findsOneWidget);
    expect(find.textContaining(_navyLabel), findsOneWidget);
    expect(sales.calls, hasLength(1));
  });
}

class _CashSaleCall {
  const _CashSaleCall({
    required this.items,
    required this.method,
    required this.discount,
    required this.notes,
    required this.bankAccountId,
  });

  final List<LineItemInput> items;
  final PaymentMethod method;
  final double discount;
  final String? notes;
  final String? bankAccountId;
}

class _RecordingSaleService extends SaleService {
  _RecordingSaleService(super._db);

  final calls = <_CashSaleCall>[];
  Object? failure;
  Completer<String>? completion;

  @override
  Future<String> createCashSale(
    List<LineItemInput> items,
    PaymentMethod method, {
    double discount = 0,
    String? notes,
    String? bankAccountId,
  }) async {
    calls.add(_CashSaleCall(
      items: List.unmodifiable(items),
      method: method,
      discount: discount,
      notes: notes,
      bankAccountId: bankAccountId,
    ));
    if (failure case final error?) throw error;
    if (completion case final pending?) return pending.future;
    return 'sale-1';
  }
}
