import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/inventory/presentation/stock_in_screen.dart';
import 'package:wm_app/features/inventory/presentation/stock_out_screen.dart';
import 'package:wm_app/features/products/presentation/product_detail_screen.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/stock_adjustments/presentation/stock_adjustment_screen.dart';
import 'package:wm_app/services/inventory_service.dart';
import 'package:wm_app/services/stock_adjustment_service.dart';

const _variantLabel = '8 GB · 256 GB · Navy · SKU A55-8-256-NAVY';

void main() {
  late AppDatabase database;
  late Product product;
  late ProductVariant defaultVariant;
  late ProductVariant navyVariant;
  late StockTransaction history;
  late _RecordingInventoryService inventory;
  late _RecordingAdjustmentService adjustments;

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
      barcode: '1234567890',
      purchasePrice: 110,
      sellingPrice: 150,
      quantity: 3,
      minStock: 1,
      isDefault: false,
      createdAt: now,
      updatedAt: now,
    );
    history = StockTransaction(
      id: 'movement-navy',
      productId: product.id,
      variantId: navyVariant.id,
      type: StockTransactionType.stockIn.index,
      quantity: 3,
      unitPrice: 110,
      total: 330,
      reason: 'Opening stock for variant',
      createdAt: now,
    );
    inventory = _RecordingInventoryService(database, product);
    adjustments = _RecordingAdjustmentService(database);
  });

  tearDown(() => database.close());

  List<Override> productOverrides() => [
        productListProvider.overrideWith((ref) async => [product]),
        productVariantsProvider(product.id)
            .overrideWith((ref) async => [defaultVariant, navyVariant]),
        productByIdProvider(product.id).overrideWith((ref) async => product),
        productStockHistoryProvider(product.id)
            .overrideWith((ref) async => [history]),
      ];

  Widget app(Widget child, {List<Override> extra = const []}) => ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          inventoryServiceProvider.overrideWithValue(inventory),
          stockAdjustmentServiceProvider.overrideWithValue(adjustments),
          ...productOverrides(),
          ...extra,
        ],
        child: MaterialApp(home: child),
      );

  Future<void> chooseNavyVariant(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('stock-variant-selector')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_variantLabel).last);
    await tester.pumpAndSettle();
  }

  testWidgets('Stock In sends the chosen variant and its purchase price',
      (tester) async {
    await tester.pumpWidget(app(const StockInScreen(productId: 'phone-1')));
    await tester.pumpAndSettle();
    await chooseNavyVariant(tester);
    await tester.enterText(
      find.byKey(const ValueKey('stock-in-quantity')),
      '2',
    );
    await tester.tap(find.text('Add Stock'));
    await tester.pumpAndSettle();

    expect(inventory.movements, hasLength(1));
    expect(inventory.movements.single.productId, 'phone-1');
    expect(inventory.movements.single.variantId, 'variant-navy');
    expect(inventory.movements.single.delta, 2);
    expect(inventory.movements.single.type, StockTransactionType.stockIn);
    expect(inventory.movements.single.unitPrice, 110);
  });

  testWidgets('Stock Out blocks a request greater than selected variant stock',
      (tester) async {
    await tester.pumpWidget(app(const StockOutScreen(productId: 'phone-1')));
    await tester.pumpAndSettle();
    await chooseNavyVariant(tester);
    await tester.enterText(
      find.byKey(const ValueKey('stock-out-quantity')),
      '4',
    );
    await tester.tap(find.text('Remove Stock'));
    await tester.pumpAndSettle();

    expect(inventory.movements, isEmpty);
    expect(find.text('Available stock: 3'), findsOneWidget);
  });

  testWidgets('Stock In rejects a negative unit price without submitting',
      (tester) async {
    await tester.pumpWidget(app(const StockInScreen(productId: 'phone-1')));
    await tester.pumpAndSettle();
    await chooseNavyVariant(tester);
    await tester.enterText(
      find.byKey(const ValueKey('stock-in-quantity')),
      '1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('stock-in-unit-price')),
      '-1',
    );
    await tester.tap(find.text('Add Stock'));
    await tester.pumpAndSettle();

    expect(
      find.text('Enter a valid unit price of zero or more.'),
      findsOneWidget,
    );
    expect(inventory.movements, isEmpty);
  });

  testWidgets('Stock Adjustment sends direction, reason, and variant',
      (tester) async {
    await tester.pumpWidget(
      app(const StockAdjustmentScreen(productId: 'phone-1')),
    );
    await tester.pumpAndSettle();
    await chooseNavyVariant(tester);
    await tester.tap(find.byKey(const ValueKey('stock-adjustment-decrease')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stock-adjustment-reason')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Damaged').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('stock-adjustment-quantity')),
      '2',
    );
    await tester.ensureVisible(find.text('Submit Adjustment'));
    await tester.tap(find.text('Submit Adjustment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();

    expect(adjustments.calls, hasLength(1));
    expect(adjustments.calls.single.productId, 'phone-1');
    expect(adjustments.calls.single.variantId, 'variant-navy');
    expect(adjustments.calls.single.quantity, 2);
    expect(adjustments.calls.single.increase, isFalse);
    expect(adjustments.calls.single.reason, 'Damaged');
  });

  testWidgets('Stock Adjustment requires a reason before submitting',
      (tester) async {
    await tester.pumpWidget(
      app(const StockAdjustmentScreen(productId: 'phone-1')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('stock-adjustment-quantity')),
      '1',
    );
    await tester.ensureVisible(find.text('Submit Adjustment'));
    await tester.tap(find.text('Submit Adjustment'));
    await tester.pumpAndSettle();

    expect(find.text('Select an adjustment reason.'), findsOneWidget);
    expect(adjustments.calls, isEmpty);
  });

  testWidgets('Stock Adjustment shows the preselected variant stock',
      (tester) async {
    await tester.pumpWidget(
      app(const StockAdjustmentScreen(productId: 'phone-1')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Current stock: 5'), findsOneWidget);
  });

  testWidgets('Product Details history identifies the moved variant',
      (tester) async {
    await tester
        .pumpWidget(app(const ProductDetailScreen(productId: 'phone-1')));
    await tester.pumpAndSettle();

    expect(find.text('Variant: $_variantLabel'), findsOneWidget);
    expect(find.textContaining('Opening stock for variant'), findsOneWidget);
    expect(find.text('+3.0'), findsOneWidget);
  });

  testWidgets('Stock In shows service errors and keeps the form available',
      (tester) async {
    inventory.failure = const ValidationException('Movement blocked');
    await tester.pumpWidget(app(const StockInScreen(productId: 'phone-1')));
    await tester.pumpAndSettle();
    await chooseNavyVariant(tester);
    await tester.enterText(
      find.byKey(const ValueKey('stock-in-quantity')),
      '1',
    );
    await tester.tap(find.text('Add Stock'));
    await tester.pumpAndSettle();

    expect(find.text('Movement blocked'), findsOneWidget);
    expect(find.byKey(const ValueKey('stock-in-quantity')), findsOneWidget);
    expect(inventory.movements, hasLength(1));
  });

  testWidgets('Stock form shows product loading errors without submitting',
      (tester) async {
    await tester.pumpWidget(
      app(
        const StockInScreen(productId: 'phone-1'),
        extra: [
          productListProvider.overrideWith(
            (ref) async => throw StateError('Local database unavailable'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not load products.'), findsOneWidget);
    expect(inventory.movements, isEmpty);
  });
}

class _StockMovementCall {
  const _StockMovementCall({
    required this.productId,
    required this.variantId,
    required this.delta,
    required this.type,
    required this.unitPrice,
  });

  final String productId;
  final String? variantId;
  final double delta;
  final StockTransactionType type;
  final double unitPrice;
}

class _RecordingInventoryService extends InventoryService {
  _RecordingInventoryService(AppDatabase database, this.product)
      : super(database);

  final Product product;
  final movements = <_StockMovementCall>[];
  Object? failure;

  @override
  Future<Product> moveStock({
    required String productId,
    required double delta,
    required StockTransactionType type,
    required double unitPrice,
    String? variantId,
    String? referenceId,
    String? reason,
    bool allowNegative = false,
  }) async {
    movements.add(_StockMovementCall(
      productId: productId,
      variantId: variantId,
      delta: delta,
      type: type,
      unitPrice: unitPrice,
    ));
    if (failure case final error?) throw error;
    return product;
  }
}

class _StockAdjustmentCall {
  const _StockAdjustmentCall({
    required this.productId,
    required this.quantity,
    required this.increase,
    required this.reason,
    required this.variantId,
  });

  final String productId;
  final double quantity;
  final bool increase;
  final String reason;
  final String? variantId;
}

class _RecordingAdjustmentService extends StockAdjustmentService {
  _RecordingAdjustmentService(AppDatabase database) : super(database);

  final calls = <_StockAdjustmentCall>[];

  @override
  Future<void> adjustStock(
    String productId,
    double quantity,
    bool increase,
    String reason, {
    String? notes,
    String? variantId,
  }) async {
    calls.add(_StockAdjustmentCall(
      productId: productId,
      quantity: quantity,
      increase: increase,
      reason: reason,
      variantId: variantId,
    ));
  }
}
