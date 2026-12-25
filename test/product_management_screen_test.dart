import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/product_repository.dart';
import 'package:wm_app/features/products/presentation/add_edit_product_screen.dart';
import 'package:wm_app/features/products/presentation/product_detail_screen.dart';
import 'package:wm_app/features/products/presentation/product_list_screen.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/services/product_service.dart';
import 'package:wm_app/services/product_variant_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late _RecordingProductService productService;
  late _RecordingProductVariantService variantService;
  late GoRouter router;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    productService = _RecordingProductService(database);
    variantService = _RecordingProductVariantService(database);
  });

  tearDown(() async => database.close());

  Widget app(
      {required String initialLocation, List<Override> extra = const []}) {
    router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/products',
          builder: (context, state) => const ProductListScreen(),
        ),
        GoRoute(
          path: '/products/add',
          builder: (context, state) => AddEditProductScreen(
            barcode: state.uri.queryParameters['barcode'],
          ),
        ),
        GoRoute(
          path: '/products/:id/edit',
          builder: (context, state) => AddEditProductScreen(
            productId: state.pathParameters['id'],
          ),
        ),
        GoRoute(
          path: '/products/:id',
          builder: (context, state) => ProductDetailScreen(
            productId: state.pathParameters['id']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        productServiceProvider.overrideWithValue(productService),
        productVariantServiceProvider.overrideWithValue(variantService),
        productListProvider.overrideWith((ref) async => const <Product>[]),
        productCategoriesProvider
            .overrideWith((ref) async => const <Category>[]),
        productSuppliersProvider
            .overrideWith((ref) async => const <Supplier>[]),
        ...extra,
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  Future<void> pumpSettled(WidgetTester tester) async {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
  }

  testWidgets('Add Product preserves scanned barcode and saves through service',
      (tester) async {
    await tester.pumpWidget(app(initialLocation: '/products'));
    await pumpSettled(tester);
    router.push('/products/add?barcode=8901234567890');
    await pumpSettled(tester);
    await tester.enterText(
      find.byKey(const ValueKey('product-name')),
      'Phone A',
    );
    await tester.enterText(find.byKey(const ValueKey('product-sku')), 'PH-A');
    await tester.enterText(
      find.byKey(const ValueKey('product-purchase-price')),
      '70000',
    );
    await tester.enterText(
      find.byKey(const ValueKey('product-selling-price')),
      '80000',
    );
    await tester.enterText(find.byKey(const ValueKey('product-quantity')), '3');
    await tester.enterText(
      find.byKey(const ValueKey('product-min-stock')),
      '1',
    );
    await tester.enterText(
        find.byKey(const ValueKey('product-notes')), 'New stock');
    await tester.ensureVisible(find.text('Save Product'));
    await tester.tap(find.text('Save Product'));
    await pumpSettled(tester);

    expect(productService.created, isNotNull);
    expect(productService.created!.name.value, 'Phone A');
    expect(productService.created!.sku.value, 'PH-A');
    expect(productService.created!.barcode.value, '8901234567890');
    expect(productService.created!.quantity.value, 3);
    expect(productService.created!.minStock.value, 1);
    expect(productService.created!.notes.value, 'New stock');
  });

  testWidgets('mobile product captures optional phone specifications',
      (tester) async {
    await tester.pumpWidget(app(initialLocation: '/products'));
    await pumpSettled(tester);
    router.push('/products/add');
    await pumpSettled(tester);
    await tester.tap(find.byKey(const ValueKey('product-type')));
    await pumpSettled(tester);
    await tester.tap(find.text('Mobile Phone').last);
    await pumpSettled(tester);

    await tester.enterText(find.byKey(const ValueKey('product-name')), 'Phone');
    await tester.enterText(
        find.byKey(const ValueKey('product-purchase-price')), '70000');
    await tester.enterText(
        find.byKey(const ValueKey('product-selling-price')), '80000');
    await tester.enterText(find.byKey(const ValueKey('product-brand')), 'Acme');
    await tester.enterText(find.byKey(const ValueKey('product-model')), 'X1');
    await tester.enterText(find.byKey(const ValueKey('product-ram')), '8 GB');
    await tester.enterText(
        find.byKey(const ValueKey('product-storage')), '256 GB');
    await tester.enterText(find.byKey(const ValueKey('product-color')), 'Blue');
    await tester.ensureVisible(find.text('Save Product'));
    await tester.tap(find.text('Save Product'));
    await pumpSettled(tester);

    expect(productService.created!.productType.value, 'mobile_phone');
    expect(productService.created!.brand.value, 'Acme');
    expect(productService.created!.model.value, 'X1');
    expect(productService.created!.ram.value, '8 GB');
    expect(productService.created!.storage.value, '256 GB');
    expect(productService.created!.color.value, 'Blue');
  });

  testWidgets('general product does not show or persist phone specifications',
      (tester) async {
    await tester.pumpWidget(app(initialLocation: '/products'));
    await pumpSettled(tester);
    router.push('/products/add');
    await pumpSettled(tester);

    expect(find.byKey(const ValueKey('product-brand')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('product-name')), 'Case');
    await tester.enterText(
        find.byKey(const ValueKey('product-purchase-price')), '100');
    await tester.enterText(
        find.byKey(const ValueKey('product-selling-price')), '200');
    await tester.ensureVisible(find.text('Save Product'));
    await tester.tap(find.text('Save Product'));
    await pumpSettled(tester);

    expect(productService.created!.productType.value, 'general');
    expect(productService.created!.brand.value, isNull);
    expect(productService.created!.model.value, isNull);
    expect(productService.created!.ram.value, isNull);
    expect(productService.created!.storage.value, isNull);
    expect(productService.created!.color.value, isNull);
  });

  testWidgets('Edit Product loads existing values and submits updates',
      (tester) async {
    final existing = _product();
    await tester.pumpWidget(
      app(
        initialLocation: '/products',
        extra: [
          productByIdProvider.overrideWith((ref, id) async => existing),
        ],
      ),
    );
    await pumpSettled(tester);
    router.push('/products/product-1/edit');
    await pumpSettled(tester);

    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('product-name')))
          .controller
          ?.text,
      'Galaxy A55',
    );
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('add-product-barcode')),
          )
          .controller
          ?.text,
      '8901234567890',
    );

    await tester.enterText(
      find.byKey(const ValueKey('product-name')),
      'Galaxy A55 5G',
    );
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await pumpSettled(tester);

    expect(productService.updatedId, 'product-1');
    expect(productService.updated!.name.value, 'Galaxy A55 5G');
    expect(productService.updated!.quantity.value, existing.quantity);
  });

  testWidgets('Edit Product restores saved mobile specifications',
      (tester) async {
    final existing = _product(
      productType: 'mobile_phone',
      brand: 'Acme',
      model: 'X1',
      ram: '8 GB',
      storage: '256 GB',
      color: 'Blue',
    );
    await tester.pumpWidget(
      app(
        initialLocation: '/products',
        extra: [
          productByIdProvider.overrideWith((ref, id) async => existing),
        ],
      ),
    );
    await pumpSettled(tester);
    router.push('/products/product-1/edit');
    await pumpSettled(tester);

    expect(find.byKey(const ValueKey('product-brand')), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('product-brand')))
          .controller
          ?.text,
      'Acme',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('product-ram')))
          .controller
          ?.text,
      '8 GB',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('product-storage')))
          .controller
          ?.text,
      '256 GB',
    );
  });

  testWidgets('Product Details shows saved mobile specifications',
      (tester) async {
    await tester.pumpWidget(
      app(
        initialLocation: '/products',
        extra: [
          productByIdProvider.overrideWith(
            (ref, id) async => _product(
              productType: 'mobile_phone',
              brand: 'Acme',
              model: 'X1',
              ram: '8 GB',
              storage: '256 GB',
              color: 'Blue',
            ),
          ),
          productStockHistoryProvider
              .overrideWith((ref, id) async => const <StockTransaction>[]),
          productVariantsProvider
              .overrideWith((ref, id) async => const <ProductVariant>[]),
        ],
      ),
    );
    await pumpSettled(tester);
    router.push('/products/product-1');
    await pumpSettled(tester);

    expect(find.text('Mobile Specifications'), findsOneWidget);
    expect(find.text('Brand'), findsOneWidget);
    expect(find.text('Acme'), findsOneWidget);
    expect(find.text('8 GB'), findsOneWidget);
    expect(find.text('256 GB'), findsOneWidget);
    expect(find.text('Blue'), findsOneWidget);
  });

  testWidgets('Product Details shows saved category and supplier names',
      (tester) async {
    await tester.pumpWidget(
      app(
        initialLocation: '/products',
        extra: [
          productByIdProvider.overrideWith(
            (ref, id) async => _product(
              categoryId: 'category-id',
              supplierId: 'supplier-id',
            ),
          ),
          productCategoryProvider.overrideWith(
            (ref, id) async =>
                const Category(id: 'category-id', name: 'Accessories'),
          ),
          productSupplierProvider.overrideWith(
            (ref, id) async => Supplier(
              id: 'supplier-id',
              name: 'Trusted Wholesale',
              createdAt: DateTime(2026, 10, 27),
            ),
          ),
          productStockHistoryProvider
              .overrideWith((ref, id) async => const <StockTransaction>[]),
          productVariantsProvider
              .overrideWith((ref, id) async => const <ProductVariant>[]),
        ],
      ),
    );
    await pumpSettled(tester);
    router.push('/products/product-1');
    await pumpSettled(tester);

    expect(find.text('Accessories'), findsOneWidget);
    expect(find.text('Trusted Wholesale'), findsOneWidget);
    expect(find.textContaining('category-id'), findsNothing);
    expect(find.textContaining('supplier-id'), findsNothing);
  });

  testWidgets('Product Details explains missing and unavailable relations',
      (tester) async {
    await tester.pumpWidget(
      app(
        initialLocation: '/products',
        extra: [
          productByIdProvider.overrideWith(
            (ref, id) async => _product(
              categoryId: 'missing-category',
              supplierId: 'missing-supplier',
            ),
          ),
          productCategoryProvider.overrideWith(
            (ref, id) async => throw StateError('lookup failed'),
          ),
          productSupplierProvider.overrideWith((ref, id) async => null),
          productStockHistoryProvider
              .overrideWith((ref, id) async => const <StockTransaction>[]),
          productVariantsProvider
              .overrideWith((ref, id) async => const <ProductVariant>[]),
        ],
      ),
    );
    await pumpSettled(tester);
    router.push('/products/product-1');
    await pumpSettled(tester);

    expect(find.text('Unavailable'), findsOneWidget);
    expect(find.text('Unknown supplier'), findsOneWidget);
    expect(find.textContaining('missing-category'), findsNothing);
    expect(find.textContaining('missing-supplier'), findsNothing);
  });

  testWidgets('Product Details adds a variant through the editor',
      (tester) async {
    final defaultVariant = _variant(
      id: 'default:variant-product',
      isDefault: true,
      color: 'Blue',
      sku: 'A55-BASE',
    );
    await tester.pumpWidget(
      app(
        initialLocation: '/products/variant-product',
        extra: [
          productByIdProvider.overrideWith(
            (ref, id) async => _product(
                id: 'variant-product',
                productType: 'mobile_phone',
                color: 'Blue'),
          ),
          productStockHistoryProvider
              .overrideWith((ref, id) async => const <StockTransaction>[]),
          productVariantsProvider
              .overrideWith((ref, id) async => [defaultVariant]),
        ],
      ),
    );
    await pumpSettled(tester);

    await tester.ensureVisible(find.text('Add').last);
    await tester.tap(find.text('Add').last);
    await pumpSettled(tester);
    await tester.enterText(find.byKey(const ValueKey('variant-ram')), '8 GB');
    await tester.enterText(
      find.byKey(const ValueKey('variant-storage')),
      '256 GB',
    );
    await tester.enterText(
      find.byKey(const ValueKey('variant-color')),
      'Navy',
    );
    await tester.enterText(
      find.byKey(const ValueKey('variant-sku')),
      'NAVY-8-256',
    );
    await tester.enterText(
      find.byKey(const ValueKey('variant-opening-quantity')),
      '1',
    );
    await tester.tap(find.text('Add variant'));
    await pumpSettled(tester);

    expect(variantService.created?.color, 'Navy');
    expect(variantService.created?.sku, 'NAVY-8-256');
    expect(variantService.openingQuantity, 1);
    expect(find.text('Variant added.'), findsOneWidget);
  });

  testWidgets('Product Details edits a variant without editing its stock',
      (tester) async {
    const blue = ProductVariantInput(
      ram: '8 GB',
      storage: '256 GB',
      color: 'Blue',
      sku: 'BLUE-8-256',
      purchasePrice: 70000,
      sellingPrice: 80000,
      minStock: 2,
    );
    final variant = _variant(
      id: 'variant-blue',
      ram: blue.ram,
      storage: blue.storage,
      color: blue.color,
      sku: blue.sku,
      quantity: 2,
    );
    await tester.pumpWidget(
      app(
        initialLocation: '/products/variant-product',
        extra: [
          productByIdProvider.overrideWith(
            (ref, id) async => _product(
              id: 'variant-product',
              productType: 'mobile_phone',
            ),
          ),
          productStockHistoryProvider
              .overrideWith((ref, id) async => const <StockTransaction>[]),
          productVariantsProvider.overrideWith(
              (ref, id) async => [_variant(isDefault: true), variant]),
        ],
      ),
    );
    await pumpSettled(tester);

    await tester.ensureVisible(
      find.byKey(const ValueKey('variant-actions-variant-blue')),
    );
    await tester
        .tap(find.byKey(const ValueKey('variant-actions-variant-blue')));
    await pumpSettled(tester);
    await tester.tap(find.text('Edit').last);
    await pumpSettled(tester);
    await tester.enterText(
      find.byKey(const ValueKey('variant-color')),
      'Midnight',
    );
    await tester.tap(find.text('Save changes'));
    await pumpSettled(tester);

    expect(variantService.updatedId, 'variant-blue');
    expect(variantService.updated?.color, 'Midnight');
    expect(variantService.updated?.sellingPrice, 80000);
  });

  testWidgets('Product Details confirms removal and shows safety errors',
      (tester) async {
    final unused = _variant(id: 'variant-unused', color: 'Green');
    final used = _variant(
      id: 'variant-used',
      color: 'Red',
      quantity: 1,
    );
    variantService.blockedRemovalId = used.id;
    await tester.pumpWidget(
      app(
        initialLocation: '/products/variant-product',
        extra: [
          productByIdProvider.overrideWith(
            (ref, id) async => _product(id: 'variant-product'),
          ),
          productStockHistoryProvider
              .overrideWith((ref, id) async => const <StockTransaction>[]),
          productVariantsProvider.overrideWith(
            (ref, id) async => [_variant(isDefault: true), unused, used],
          ),
        ],
      ),
    );
    await pumpSettled(tester);

    await tester.ensureVisible(
      find.byKey(const ValueKey('variant-actions-variant-unused')),
    );
    await tester
        .tap(find.byKey(const ValueKey('variant-actions-variant-unused')));
    await pumpSettled(tester);
    await tester.tap(find.text('Remove').last);
    await pumpSettled(tester);
    await tester.tap(find.text('Continue'));
    await pumpSettled(tester);
    expect(variantService.removedId, unused.id);
    await tester.pump(const Duration(seconds: 5));
    await pumpSettled(tester);

    await tester.ensureVisible(
      find.byKey(const ValueKey('variant-actions-variant-used')),
    );
    await tester
        .tap(find.byKey(const ValueKey('variant-actions-variant-used')));
    await pumpSettled(tester);
    await tester.tap(find.text('Remove').last);
    await pumpSettled(tester);
    await tester.tap(find.text('Continue'));
    await pumpSettled(tester);
    expect(
      find.text(
          'A variant with stock or transaction history cannot be removed'),
      findsOneWidget,
    );
    expect(variantService.removedId, unused.id);
  });

  testWidgets('Add Product validates required and numeric fields',
      (tester) async {
    await tester.pumpWidget(app(initialLocation: '/products'));
    await pumpSettled(tester);
    router.push('/products/add');
    await pumpSettled(tester);
    await tester.ensureVisible(find.text('Save Product'));
    await tester.tap(find.text('Save Product'));
    await pumpSettled(tester);

    expect(find.text('Enter a product name.'), findsOneWidget);
    expect(find.text('Enter a valid purchase price.'), findsOneWidget);
    expect(productService.created, isNull);
  });

  testWidgets('product list shows real records and filters search',
      (tester) async {
    await tester.pumpWidget(
      app(
        initialLocation: '/products',
        extra: [
          productListProvider.overrideWith(
            (ref) async =>
                [_product(), _product(id: 'product-2', name: 'Case')],
          ),
        ],
      ),
    );
    await pumpSettled(tester);

    expect(find.byKey(const ValueKey('product-row-product-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-row-product-2')), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('product-search')), 'Case');
    await pumpSettled(tester);

    expect(find.byKey(const ValueKey('product-row-product-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-row-product-1')), findsNothing);
  });

  testWidgets('product list search matches mobile brand and model',
      (tester) async {
    await tester.pumpWidget(
      app(
        initialLocation: '/products',
        extra: [
          productListProvider.overrideWith((ref) async => [
                _product(
                  productType: 'mobile_phone',
                  brand: 'Acme',
                  model: 'X1',
                ),
                _product(id: 'product-2', name: 'Protective Case'),
              ]),
        ],
      ),
    );
    await pumpSettled(tester);

    await tester.enterText(
      find.byKey(const ValueKey('product-search')),
      'Acme',
    );
    await pumpSettled(tester);
    expect(find.byKey(const ValueKey('product-row-product-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('product-row-product-2')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('product-search')),
      'X1',
    );
    await pumpSettled(tester);
    expect(find.byKey(const ValueKey('product-row-product-1')), findsOneWidget);
  });

  testWidgets('empty product list shows an honest empty state', (tester) async {
    await tester.pumpWidget(app(initialLocation: '/products'));
    await pumpSettled(tester);

    expect(find.text('No products yet'), findsOneWidget);
    expect(find.textContaining('Example products'), findsNothing);
  });

  test('ProductRepository finds the persisted product by its barcode',
      () async {
    final repository = ProductRepository(database);
    await repository.create(
      ProductsCompanion.insert(
        id: 'product-1',
        name: 'Galaxy A55',
        barcode: const drift.Value('8901234567890'),
        purchasePrice: 70000,
        sellingPrice: 80000,
        createdAt: DateTime(2026, 10, 27),
        updatedAt: DateTime(2026, 10, 27),
      ),
    );

    expect(
        (await repository.getByBarcode('8901234567890'))?.name, 'Galaxy A55');
  });

  test('ProductService persists normalized mobile specifications atomically',
      () async {
    final service = ProductService(database);
    await service.create(
      ProductsCompanion.insert(
        id: 'mobile-product',
        name: 'Phone X1',
        productType: const drift.Value('mobile_phone'),
        brand: const drift.Value(' Acme '),
        model: const drift.Value(' X1 '),
        ram: const drift.Value(' 8 GB '),
        storage: const drift.Value(' 256 GB '),
        color: const drift.Value(' Blue '),
        purchasePrice: 70000,
        sellingPrice: 80000,
        quantity: const drift.Value(2),
        createdAt: DateTime(2026, 10, 27),
        updatedAt: DateTime(2026, 10, 27),
      ),
    );

    final persisted =
        await ProductRepository(database).getById('mobile-product');
    final history = await (database.select(database.stockTransactions)
          ..where((row) => row.productId.equals('mobile-product')))
        .get();

    expect(persisted.productType, 'mobile_phone');
    expect(persisted.brand, 'Acme');
    expect(persisted.model, 'X1');
    expect(persisted.ram, '8 GB');
    expect(persisted.storage, '256 GB');
    expect(persisted.color, 'Blue');
    expect(persisted.quantity, 2);
    expect(history, hasLength(1));
  });
}

Product _product({
  String id = 'product-1',
  String name = 'Galaxy A55',
  String productType = 'general',
  String? brand,
  String? model,
  String? ram,
  String? storage,
  String? color,
  String? categoryId,
  String? supplierId,
}) =>
    Product(
      id: id,
      name: name,
      productType: productType,
      brand: brand,
      model: model,
      ram: ram,
      storage: storage,
      color: color,
      categoryId: categoryId,
      supplierId: supplierId,
      sku: 'A55-NAVY',
      barcode: '8901234567890',
      purchasePrice: 85000,
      sellingPrice: 95000,
      quantity: 4,
      minStock: 2,
      notes: 'Existing note',
      createdAt: DateTime(2026, 10, 27, 12),
      updatedAt: DateTime(2026, 10, 27, 12),
    );

ProductVariant _variant({
  String id = 'variant-default',
  String productId = 'variant-product',
  String? ram,
  String? storage,
  String? color,
  String? sku,
  String? barcode,
  double quantity = 0,
  bool isDefault = false,
}) =>
    ProductVariant(
      id: id,
      productId: productId,
      ram: ram,
      storage: storage,
      color: color,
      sku: sku,
      barcode: barcode,
      purchasePrice: 70000,
      sellingPrice: 80000,
      quantity: quantity,
      minStock: 2,
      isDefault: isDefault,
      createdAt: DateTime(2026, 10, 27),
      updatedAt: DateTime(2026, 10, 27),
    );

class _RecordingProductService extends ProductService {
  _RecordingProductService(super.db);

  ProductsCompanion? created;
  ProductsCompanion? updated;
  String? updatedId;

  @override
  Future<void> create(ProductsCompanion product) async {
    created = product;
  }

  @override
  Future<void> update(String id, ProductsCompanion changes) async {
    updatedId = id;
    updated = changes;
  }
}

class _RecordingProductVariantService extends ProductVariantService {
  _RecordingProductVariantService(super.db);

  ProductVariantInput? created;
  double? openingQuantity;
  String? updatedId;
  ProductVariantInput? updated;
  String? removedId;
  String? blockedRemovalId;

  @override
  Future<String> create({
    required String productId,
    required ProductVariantInput input,
    double openingQuantity = 0,
  }) async {
    created = input;
    this.openingQuantity = openingQuantity;
    return 'new-variant';
  }

  @override
  Future<void> update({
    required String productId,
    required String variantId,
    required ProductVariantInput input,
  }) async {
    updatedId = variantId;
    updated = input;
  }

  @override
  Future<void> remove({
    required String productId,
    required String variantId,
  }) async {
    if (variantId == blockedRemovalId) {
      throw const ValidationException(
        'A variant with stock or transaction history cannot be removed',
      );
    }
    removedId = variantId;
  }
}
