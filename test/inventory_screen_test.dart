import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/features/inventory/presentation/inventory_screen.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';

void main() {
  late GoRouter router;

  List<Product> inventoryFixtures() {
    final createdAt = DateTime(2026, 10, 27);
    return [
      Product(
        id: 'phone-low',
        name: 'Navy Phone',
        productType: 'mobile_phone',
        brand: 'Acme',
        model: 'N1',
        sku: 'PHONE-LOW',
        barcode: '89000001',
        categoryId: 'phones',
        purchasePrice: 1000,
        sellingPrice: 1500,
        quantity: 2,
        minStock: 2,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
      Product(
        id: 'case-out',
        name: 'Clear Case',
        productType: 'general',
        sku: 'CASE-OUT',
        categoryId: 'accessories',
        purchasePrice: 50,
        sellingPrice: 100,
        quantity: 0,
        minStock: 1,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
      Product(
        id: 'phone-ready',
        name: 'Ready Phone',
        productType: 'general',
        categoryId: 'phones',
        purchasePrice: 200,
        sellingPrice: 350,
        quantity: 5,
        minStock: 2,
        createdAt: createdAt,
        updatedAt: createdAt,
      ),
    ];
  }

  Widget app({String initialLocation = '/inventory'}) {
    router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/inventory',
          builder: (context, state) => const InventoryScreen(),
        ),
        GoRoute(
          path: '/products/:id',
          builder: (context, state) => Scaffold(
            body: Text('Opened ${state.pathParameters['id']}'),
          ),
        ),
        GoRoute(
          path: '/scanner',
          builder: (context, state) => const Scaffold(
            body: Text('Scanner route'),
          ),
        ),
        GoRoute(
          path: '/products/add',
          builder: (context, state) => const Scaffold(
            body: Text('Add product route'),
          ),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        productListProvider.overrideWith((ref) async => inventoryFixtures()),
        productCategoriesProvider.overrideWith(
          (ref) async => const [
            Category(id: 'phones', name: 'Phones'),
            Category(id: 'accessories', name: 'Accessories'),
          ],
        ),
        businessCurrencyProvider.overrideWith((ref) async => 'PKR'),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  Future<void> pumpInventory(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }

  Finder inventoryScrollable() => find.descendant(
        of: find.byKey(const ValueKey('inventory-scroll')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      );

  Future<void> showProduct(WidgetTester tester, String productId) async {
    await tester.scrollUntilVisible(
      find.byKey(ValueKey('inventory-product-$productId')),
      250,
      scrollable: inventoryScrollable(),
    );
    await tester.ensureVisible(
      find.byKey(ValueKey('inventory-product-$productId')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows saved stock metrics and opens the real product ID',
      (tester) async {
    await pumpInventory(tester);

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('inventory-metric-products')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('inventory-metric-units')),
        matching: find.text('7'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('inventory-metric-low-stock')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('inventory-metric-out-of-stock')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    await showProduct(tester, 'phone-low');
    expect(find.text('Navy Phone'), findsOneWidget);
    expect(find.text('SKU: PHONE-LOW'), findsOneWidget);
    expect(find.text('PKR 1,500.00'), findsOneWidget);
    expect(find.text('Preview data'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('inventory-product-phone-low')));
    await tester.pumpAndSettle();

    expect(find.text('Opened phone-low'), findsOneWidget);
  });

  testWidgets('stock status filters use saved quantities and thresholds',
      (tester) async {
    await pumpInventory(tester);

    await tester.tap(
      find.byKey(const ValueKey('inventory-status-out-of-stock')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Clear Case'), findsOneWidget);
    expect(find.text('Navy Phone'), findsNothing);
    expect(find.text('Ready Phone'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('inventory-status-low-stock')));
    await tester.pumpAndSettle();
    expect(find.text('Navy Phone'), findsOneWidget);
    expect(find.text('Clear Case'), findsNothing);
  });

  testWidgets('category and product search filters narrow persisted rows',
      (tester) async {
    await pumpInventory(tester);

    await tester.tap(find.byKey(const ValueKey('inventory-category-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accessories').last);
    await tester.pumpAndSettle();
    expect(find.text('Clear Case'), findsOneWidget);
    expect(find.text('Navy Phone'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('inventory-search')),
      '89000001',
    );
    await tester.pumpAndSettle();
    expect(find.text('No products match these filters'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Clear filters'),
      250,
      scrollable: inventoryScrollable(),
    );
    await tester.ensureVisible(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('inventory-search')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('inventory-search')),
      '89000001',
    );
    await tester.pumpAndSettle();
    await showProduct(tester, 'phone-low');
    expect(find.text('Navy Phone'), findsOneWidget);
    expect(find.text('Clear Case'), findsNothing);
  });
}
