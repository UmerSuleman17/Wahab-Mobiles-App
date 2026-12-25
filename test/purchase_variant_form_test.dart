import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/bank_account_providers.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/purchases/presentation/create_purchase_screen.dart';
import 'package:wm_app/services/purchase_service.dart';

const _navyLabel = '8 GB · 256 GB · Navy · SKU A55-8-256-NAVY';
final _bankAccount = BankAccount(
  id: 'bank-account-1',
  bankName: 'Example Bank',
  accountHolder: 'Shop Owner',
  maskedIdentifier: '•••• 7890',
  nickname: 'Primary',
  requiresReentry: false,
  createdAt: DateTime(2026, 10, 27),
  updatedAt: DateTime(2026, 10, 27),
);

void main() {
  late AppDatabase database;
  late Product product;
  late ProductVariant defaultVariant;
  late ProductVariant navyVariant;
  late Supplier supplier;
  late _RecordingPurchaseService purchases;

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
    supplier = Supplier(
      id: 'supplier-1',
      name: 'Wahab Supplier',
      phone: null,
      email: null,
      address: null,
      notes: null,
      createdAt: now,
    );
    purchases = _RecordingPurchaseService(database);
  });

  tearDown(() => database.close());

  Widget app({
    bool noSuppliers = false,
    bool supplierError = false,
  }) =>
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          bankAccountsProvider.overrideWith((ref) async => [_bankAccount]),
          purchaseServiceProvider.overrideWithValue(purchases),
          productSuppliersProvider.overrideWith((ref) async {
            if (supplierError) throw StateError('supplier load failed');
            return noSuppliers ? <Supplier>[] : [supplier];
          }),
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
                      builder: (_) => const CreatePurchaseScreen(),
                    ),
                  ),
                  child: const Text('Open purchase'),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> openPurchase(
    WidgetTester tester, {
    bool noSuppliers = false,
    bool supplierError = false,
  }) async {
    await tester.pumpWidget(
      app(noSuppliers: noSuppliers, supplierError: supplierError),
    );
    await tester.tap(find.text('Open purchase'));
    await tester.pumpAndSettle();
  }

  Future<void> chooseSupplier(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('purchase-supplier-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(supplier.name).last);
    await tester.pumpAndSettle();
  }

  Future<void> chooseProductAndVariant(
    WidgetTester tester, {
    required ProductVariant variant,
  }) async {
    await tester.ensureVisible(
      find.byKey(const ValueKey('stock-product-selector')),
    );
    await tester.tap(find.byKey(const ValueKey('stock-product-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(product.name).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stock-variant-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(productVariantLabel(variant)).last);
    await tester.pumpAndSettle();
  }

  Future<void> addNavyLine(
    WidgetTester tester, {
    String quantity = '2',
  }) async {
    await chooseProductAndVariant(tester, variant: navyVariant);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-line-quantity')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('purchase-line-quantity')),
      quantity,
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('purchase-add-line')));
    await tester.tap(find.byKey(const ValueKey('purchase-add-line')));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'purchase uses selected variant ID and defaults to its purchase price',
      (tester) async {
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);

    expect(find.textContaining(_navyLabel), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('subtotal-amount'))).data,
      'PKR 220.00',
    );

    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(purchases.calls, hasLength(1));
    final call = purchases.calls.single;
    expect(call.supplierId, supplier.id);
    expect(call.method, PaymentMethod.cash);
    expect(call.status, PaymentStatus.paid);
    expect(call.items, hasLength(1));
    expect(call.items.single.productId, product.id);
    expect(call.items.single.variantId, navyVariant.id);
    expect(call.items.single.quantity, 2);
    expect(call.items.single.unitPrice, 110);
    expect(call.amountPaid, 220);
  });

  testWidgets('purchase can be paid by bank transfer', (tester) async {
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);

    final methodField = find.byKey(const ValueKey('purchase-payment-method'));
    expect(methodField, findsOneWidget);
    await tester.ensureVisible(methodField);
    await tester.tap(methodField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank Transfer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bank-account-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bank-account-bank-account-1')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(purchases.calls.single.method, PaymentMethod.bank);
    expect(purchases.calls.single.bankAccountId, _bankAccount.id);
  });

  testWidgets('pending purchase does not offer an actual payment method',
      (tester) async {
    await openPurchase(tester);
    final paymentStatus = find.byKey(const ValueKey('purchase-payment-status'));
    await tester.ensureVisible(paymentStatus);
    await tester.tap(paymentStatus);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pending').last);
    await tester.pumpAndSettle();

    expect(find.text('No payment yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-payment-method')), findsNothing);
  });

  testWidgets('purchase supports multiple variant lines, removal, and discount',
      (tester) async {
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);
    await chooseProductAndVariant(tester, variant: defaultVariant);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-line-quantity')),
    );
    await tester.tap(find.byKey(const ValueKey('purchase-add-line')));
    await tester.pumpAndSettle();

    expect(
        find.byKey(const ValueKey('purchase-line-remove-0')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('purchase-line-remove-1')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('subtotal-amount'))).data,
      'PKR 320.00',
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-line-remove-0')),
    );
    await tester.tap(find.byKey(const ValueKey('purchase-line-remove-0')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('purchase-discount')));
    await tester.enterText(
      find.byKey(const ValueKey('purchase-discount')),
      '20',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const ValueKey('total-amount'))).data,
      'PKR 80.00',
    );
  });

  testWidgets('partial purchase submits a validated payment amount',
      (tester) async {
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-payment-status')),
    );
    await tester.tap(find.byKey(const ValueKey('purchase-payment-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Partially paid').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('purchase-amount-paid')),
      '55',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(purchases.calls, hasLength(1));
    expect(purchases.calls.single.status, PaymentStatus.partiallyPaid);
    expect(purchases.calls.single.amountPaid, 55);
    expect(purchases.calls.single.items.single.variantId, navyVariant.id);
  });

  testWidgets('pending purchase submits zero paid amount', (tester) async {
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-payment-status')),
    );
    await tester.tap(find.byKey(const ValueKey('purchase-payment-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pending').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(purchases.calls, hasLength(1));
    expect(purchases.calls.single.status, PaymentStatus.pending);
    expect(purchases.calls.single.amountPaid, 0);
  });

  testWidgets('empty purchase cart or missing supplier cannot submit',
      (tester) async {
    await openPurchase(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(find.text('Select a supplier.'), findsOneWidget);
    expect(find.text('Add at least one purchase item.'), findsOneWidget);
    expect(purchases.calls, isEmpty);
  });

  testWidgets('empty supplier list shows a validation message', (tester) async {
    await openPurchase(tester, noSuppliers: true);
    expect(
      find.text('No suppliers available. Add a supplier first.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(find.text('Select a supplier.'), findsOneWidget);
    expect(purchases.calls, isEmpty);
  });

  testWidgets('supplier loading error offers a retry action', (tester) async {
    await openPurchase(tester, supplierError: true);
    expect(find.text('Could not load suppliers.'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('purchase-supplier-retry')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('purchase-supplier-retry')));
    await tester.pumpAndSettle();
    expect(find.text('Could not load suppliers.'), findsOneWidget);
    expect(purchases.calls, isEmpty);
  });

  testWidgets('purchase line rejects a non-positive quantity', (tester) async {
    await openPurchase(tester);
    await chooseProductAndVariant(tester, variant: navyVariant);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-line-quantity')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('purchase-line-quantity')),
      '0',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('purchase-add-line')));
    await tester.tap(find.byKey(const ValueKey('purchase-add-line')));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a valid quantity greater than zero.'),
      findsOneWidget,
    );
    expect(purchases.calls, isEmpty);
  });

  testWidgets('purchase line rejects invalid prices', (tester) async {
    await openPurchase(tester);
    await chooseProductAndVariant(tester, variant: navyVariant);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-line-unit-price')),
    );
    for (final value in ['not-a-price', '-1', '0', 'NaN']) {
      await tester.enterText(
        find.byKey(const ValueKey('purchase-line-unit-price')),
        value,
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('purchase-add-line')),
      );
      await tester.tap(find.byKey(const ValueKey('purchase-add-line')));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a valid purchase price greater than zero.'),
        findsOneWidget,
      );
    }
    expect(purchases.calls, isEmpty);
  });

  testWidgets('purchase line rejects a total that rounds to zero',
      (tester) async {
    await openPurchase(tester);
    await chooseProductAndVariant(tester, variant: navyVariant);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-line-quantity')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('purchase-line-quantity')),
      '0.1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('purchase-line-unit-price')),
      '0.01',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('purchase-add-line')));
    await tester.tap(find.byKey(const ValueKey('purchase-add-line')));
    await tester.pumpAndSettle();

    expect(
      find.text('Purchase line total must be greater than zero.'),
      findsOneWidget,
    );
    expect(purchases.calls, isEmpty);
  });

  testWidgets('discount equal to subtotal is rejected before service call',
      (tester) async {
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('purchase-discount')));
    await tester.enterText(
      find.byKey(const ValueKey('purchase-discount')),
      '220',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(find.text('Discount must be less than subtotal.'), findsOneWidget);
    expect(purchases.calls, isEmpty);
  });

  testWidgets('partial payment must be less than the purchase total',
      (tester) async {
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('purchase-payment-status')),
    );
    await tester.tap(find.byKey(const ValueKey('purchase-payment-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Partially paid').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('purchase-amount-paid')),
      '220',
    );
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(
      find.text('Partial payment must be less than the purchase total.'),
      findsOneWidget,
    );
    expect(purchases.calls, isEmpty);
  });

  testWidgets('purchase submission cannot be triggered twice', (tester) async {
    purchases.pendingResult = Completer<String>();
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    final button = find.byKey(const ValueKey('confirm-purchase'));
    await tester.tap(button);
    await tester.pump();

    expect(purchases.calls, hasLength(1));
    expect(
      tester
          .widget<AbsorbPointer>(
            find.byKey(const ValueKey('purchase-form-body')),
          )
          .absorbing,
      isTrue,
    );
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('New Purchase'), findsOneWidget);
    purchases.pendingResult!.complete('purchase-1');
    await tester.pumpAndSettle();
    expect(purchases.calls, hasLength(1));
    expect(find.text('Open purchase'), findsOneWidget);
  });

  testWidgets('service failure leaves purchase lines available for correction',
      (tester) async {
    purchases.failure = StateError('temporary failure');
    await openPurchase(tester);
    await chooseSupplier(tester);
    await addNavyLine(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-purchase')));
    await tester.tap(find.byKey(const ValueKey('confirm-purchase')));
    await tester.pumpAndSettle();

    expect(purchases.calls, hasLength(1));
    expect(find.textContaining(_navyLabel), findsOneWidget);
    expect(find.byKey(const ValueKey('confirm-purchase')), findsOneWidget);
  });
}

class _PurchaseCall {
  const _PurchaseCall({
    required this.supplierId,
    required this.items,
    required this.method,
    required this.status,
    required this.discount,
    required this.amountPaid,
    required this.notes,
    required this.bankAccountId,
  });

  final String supplierId;
  final List<LineItemInput> items;
  final PaymentMethod method;
  final PaymentStatus status;
  final double discount;
  final double amountPaid;
  final String? notes;
  final String? bankAccountId;
}

class _RecordingPurchaseService extends PurchaseService {
  _RecordingPurchaseService(super.database);

  final List<_PurchaseCall> calls = [];
  Object? failure;
  Completer<String>? pendingResult;

  @override
  Future<String> createPurchase(
    String supplierId,
    List<LineItemInput> items,
    PaymentMethod method,
    PaymentStatus status, {
    double discount = 0,
    double amountPaid = 0,
    String? notes,
    String? bankAccountId,
  }) async {
    calls.add(_PurchaseCall(
      supplierId: supplierId,
      items: List.unmodifiable(items),
      method: method,
      status: status,
      discount: discount,
      amountPaid: amountPaid,
      notes: notes,
      bankAccountId: bankAccountId,
    ));
    if (failure != null) throw failure!;
    if (pendingResult != null) return pendingResult!.future;
    return 'purchase-1';
  }
}
