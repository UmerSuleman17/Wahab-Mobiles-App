import 'dart:async';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:mobile_scanner/src/mobile_scanner_view_attributes.dart';
import 'package:mobile_scanner/src/objects/start_options.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/auth_session_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/routing/app_router.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/inventory/presentation/stock_in_screen.dart';
import 'package:wm_app/features/inventory/presentation/stock_out_screen.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/scanner/providers/scanner_providers.dart';
import 'package:wm_app/services/sale_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late _FakeMobileScannerPlatform scannerPlatform;
  late MobileScannerPlatform previousScannerPlatform;
  late ProviderContainer container;
  late GoRouter router;
  late Future<ProductLookupResult?> Function(String identifier) lookupHandler;
  late int lookupCalls;
  late _RecordingSaleService sales;

  tearDown(() async {
    router.dispose();
    container.dispose();
    MobileScannerPlatform.instance = previousScannerPlatform;
    await scannerPlatform.close();
    await database.close();
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openManualEntry(WidgetTester tester) async {
    await tester.tap(find.text('Manual Entry'));
    await tester.pumpAndSettle();
  }

  Future<void> searchManualCode(WidgetTester tester, String value) async {
    await tester.enterText(
        find.byKey(const ValueKey('manual-barcode-field')), value);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
  }

  Future<void> openSalesScanner(WidgetTester tester) async {
    router.go('/sales/create');
    await pumpApp(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('sale-scan-product')),
    );
    await tester.tap(find.byKey(const ValueKey('sale-scan-product')));
    await tester.pumpAndSettle();
  }

  Future<void> insertProduct({
    String id = 'product-1',
    String sku = 'A55-NAVY',
    String barcode = '8901234567890',
  }) async {
    final now = DateTime(2026, 10, 27, 12);
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: id,
            name: 'Galaxy A55',
            sku: drift.Value(sku),
            barcode: drift.Value(barcode),
            purchasePrice: 85000,
            sellingPrice: 95000,
            quantity: const drift.Value(5),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> insertVariant() async {
    final now = DateTime(2026, 10, 27, 12);
    await database.into(database.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'variant-blue',
            productId: 'product-1',
            ram: const drift.Value('8 GB'),
            storage: const drift.Value('256 GB'),
            color: const drift.Value('Blue'),
            sku: const drift.Value(' A55-256-BLUE '),
            barcode: const drift.Value(' 8901234567890-256 '),
            purchasePrice: 88000,
            sellingPrice: 99000,
            quantity: const drift.Value(2),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    await insertProduct();
    await insertVariant();
    sales = _RecordingSaleService(database);
    lookupCalls = 0;
    lookupHandler = (identifier) async {
      lookupCalls++;
      final code = identifier.trim().toLowerCase();
      if (code == '8901234567890-256' || code == 'a55-256-blue') {
        return ProductLookupResult(
          product: _scannerProduct(),
          variant: _scannerVariant(),
        );
      }
      if (code == '8901234567890' || code == 'a55-navy') {
        return ProductLookupResult(product: _scannerProduct());
      }
      return null;
    };
    scannerPlatform = _FakeMobileScannerPlatform();
    previousScannerPlatform = MobileScannerPlatform.instance;
    MobileScannerPlatform.instance = scannerPlatform;
    container = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(database),
      saleServiceProvider.overrideWithValue(sales),
      authSessionProvider.overrideWith((ref) => true),
      productLookupProvider
          .overrideWith((ref, identifier) => lookupHandler(identifier)),
      productCategoriesProvider.overrideWith((ref) async => const <Category>[]),
      productSuppliersProvider.overrideWith((ref) async => const <Supplier>[]),
      productListProvider.overrideWith((ref) async => [_scannerProduct()]),
      productByIdProvider.overrideWith((ref, id) async => _scannerProduct()),
      productStockHistoryProvider
          .overrideWith((ref, id) async => const <StockTransaction>[]),
      productVariantsProvider
          .overrideWith((ref, id) async => [_scannerVariant()]),
    ]);
    router = container.read(appRouterProvider);
    router.go('/scanner');
  });

  void scannerTest(
    String description,
    Future<void> Function(WidgetTester tester) body,
  ) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  }

  test('barcode lookup provider releases its in-memory database', () async {
    final lookupContainer = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(database),
    ]);
    try {
      final lookup = await lookupContainer
          .read(productLookupProvider('8901234567890').future);
      expect(lookup?.product.name, 'Galaxy A55');
      expect(lookup?.variant, isNull);
    } finally {
      lookupContainer.dispose();
    }
  });

  test('barcode and SKU lookups resolve the exact non-default variant',
      () async {
    final lookupContainer = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(database),
    ]);

    try {
      final byBarcode = await lookupContainer
          .read(productLookupProvider(' 8901234567890-256 ').future);
      final bySku = await lookupContainer
          .read(productLookupProvider(' a55-256-blue ').future);

      expect(byBarcode?.product.id, 'product-1');
      expect(byBarcode?.variant?.id, 'variant-blue');
      expect(bySku?.product.id, 'product-1');
      expect(bySku?.variant?.id, 'variant-blue');
    } finally {
      lookupContainer.dispose();
    }
  });

  scannerTest('Manual Entry opens a barcode or SKU input', (tester) async {
    await pumpApp(tester);

    await openManualEntry(tester);

    expect(find.text('Enter barcode or SKU'), findsOneWidget);
    expect(find.byKey(const ValueKey('manual-barcode-field')), findsOneWidget);
  });

  scannerTest('Manual Entry rejects an empty code without a lookup',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a barcode or SKU to search.'), findsOneWidget);
  });

  scannerTest('Manual Entry finds a saved product by barcode', (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, '8901234567890');

    expect(find.text('Galaxy A55'), findsOneWidget);
    expect(find.text('SKU: A55-NAVY'), findsOneWidget);
    expect(find.text('Stock: 5.0'), findsOneWidget);
    expect(find.text('View Product'), findsOneWidget);
    expect(find.text('Stock In'), findsOneWidget);
    expect(find.text('Stock Out'), findsOneWidget);
    expect(find.text('Edit Product'), findsOneWidget);
    expect(find.byKey(const ValueKey('scanner-add-to-sale')), findsNothing);
  });

  scannerTest(
      'sales-origin scan returns the exact variant and submits it in the sale',
      (tester) async {
    await openSalesScanner(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, '8901234567890-256');

    expect(find.byKey(const ValueKey('scanner-add-to-sale')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scanner-add-to-sale')));
    await tester.pumpAndSettle();

    expect(find.text('New Sale'), findsOneWidget);
    final variantField = find.byKey(const ValueKey('stock-variant-selector'));
    await tester.ensureVisible(variantField);
    expect(
      tester.state<FormFieldState<String>>(variantField).value,
      'variant-blue',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('sale-add-line')));
    await tester.tap(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sale-line-remove-0')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('confirm-sale')));
    await tester.tap(find.byKey(const ValueKey('confirm-sale')));
    await tester.pumpAndSettle();

    expect(sales.calls, hasLength(1));
    expect(sales.calls.single, hasLength(1));
    expect(sales.calls.single.single.productId, 'product-1');
    expect(sales.calls.single.single.variantId, 'variant-blue');
    expect(sales.calls.single.single.quantity, 1);
    expect(sales.calls.single.single.unitPrice, 99000);
  });

  scannerTest('repeated camera scans add only one selected sale item',
      (tester) async {
    await openSalesScanner(tester);
    scannerPlatform.emitBarcode('8901234567890-256');
    scannerPlatform.emitBarcode('8901234567890-256');
    await tester.pumpAndSettle();

    expect(lookupCalls, 1);
    expect(find.byKey(const ValueKey('scanner-add-to-sale')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scanner-add-to-sale')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('sale-add-line')));
    await tester.tap(find.byKey(const ValueKey('sale-add-line')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('confirm-sale')));
    await tester.tap(find.byKey(const ValueKey('confirm-sale')));
    await tester.pumpAndSettle();

    expect(sales.calls, hasLength(1));
    expect(sales.calls.single, hasLength(1));
    expect(sales.calls.single.single.variantId, 'variant-blue');
  });

  scannerTest('Manual Entry displays the exact scanned variant',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, '8901234567890-256');

    expect(
      find.text('Variant: 8 GB · 256 GB · Blue · SKU A55-256-BLUE'),
      findsOneWidget,
    );
    expect(find.text('Barcode: 8901234567890-256'), findsOneWidget);
    expect(find.text('Stock: 2.0'), findsOneWidget);
    expect(find.text('Selling price: 99000.00'), findsOneWidget);
  });

  scannerTest('Manual Entry finds a saved product by SKU', (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, 'a55-navy');

    expect(find.text('Galaxy A55'), findsOneWidget);
    expect(find.text('Barcode: 8901234567890'), findsOneWidget);
  });

  scannerTest('Manual Entry clears a previous result when the code changes',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, 'A55-256-BLUE');
    expect(
      find.text('Variant: 8 GB · 256 GB · Blue · SKU A55-256-BLUE'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('manual-barcode-field')),
      '8901234567890',
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Variant: 8 GB · 256 GB · Blue · SKU A55-256-BLUE'),
      findsNothing,
    );
    expect(find.text('View Product'), findsNothing);
    expect(find.text('Stock In'), findsNothing);
    expect(find.text('Stock Out'), findsNothing);
  });

  scannerTest('Manual Entry refreshes the same code on a new search',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, 'A55-256-BLUE');
    expect(lookupCalls, 1);

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(lookupCalls, 2);
  });

  scannerTest('Manual Entry ignores an old result after the code changes',
      (tester) async {
    final pendingLookup = Completer<ProductLookupResult?>();
    lookupHandler = (_) {
      lookupCalls++;
      return pendingLookup.future;
    };
    await pumpApp(tester);
    await openManualEntry(tester);
    await tester.enterText(
      find.byKey(const ValueKey('manual-barcode-field')),
      'OLD-CODE',
    );
    await tester.tap(find.text('Search'));
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('manual-barcode-field')),
      'NEW-CODE',
    );
    await tester.pump();
    pendingLookup.complete(
      ProductLookupResult(
        product: _scannerProduct(),
        variant: _scannerVariant(),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(
      find.text('Variant: 8 GB · 256 GB · Blue · SKU A55-256-BLUE'),
      findsNothing,
    );
    expect(find.text('View Product'), findsNothing);
  });

  scannerTest('unknown barcode opens Add Product with the code prefilled',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, '987654321');

    expect(find.text('Product not found'), findsOneWidget);
    expect(find.text('Scan Again'), findsOneWidget);
    await tester.tap(find.text('Add New Product'));
    await tester.pumpAndSettle();

    final barcodeField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('add-product-barcode')),
    );
    expect(barcodeField.controller?.text, '987654321');
  });

  scannerTest('scanner product action passes the product id to stock-in',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, '8901234567890');
    await tester.tap(find.text('Stock In'));
    await tester.pumpAndSettle();

    expect(find.text('Stock In'), findsOneWidget);
    final stockIn = tester.widget<StockInScreen>(find.byType(StockInScreen));
    expect(stockIn.productId, 'product-1');
  });

  scannerTest('scanner variant action preselects exact stock-in variant',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, 'A55-256-BLUE');
    await tester.tap(find.text('Stock In'));
    await tester.pumpAndSettle();

    final stockIn = tester.widget<StockInScreen>(find.byType(StockInScreen));
    expect(stockIn.variantId, 'variant-blue');
    expect(
      tester
          .state<FormFieldState<String>>(
            find.byKey(const ValueKey('stock-variant-selector')),
          )
          .value,
      'variant-blue',
    );
  });

  scannerTest('scanner variant action preselects exact stock-out variant',
      (tester) async {
    await pumpApp(tester);
    await openManualEntry(tester);
    await searchManualCode(tester, 'A55-256-BLUE');
    await tester.tap(find.text('Stock Out'));
    await tester.pumpAndSettle();

    final stockOut = tester.widget<StockOutScreen>(find.byType(StockOutScreen));
    expect(stockOut.variantId, 'variant-blue');
    expect(
      tester
          .state<FormFieldState<String>>(
            find.byKey(const ValueKey('stock-variant-selector')),
          )
          .value,
      'variant-blue',
    );
  });

  scannerTest('camera lookup opens one result for repeated scan events',
      (tester) async {
    await pumpApp(tester);

    scannerPlatform.emitBarcode('8901234567890');
    scannerPlatform.emitBarcode('8901234567890');
    await tester.pumpAndSettle();

    expect(find.text('Galaxy A55'), findsOneWidget);
    expect(find.text('Product not found'), findsNothing);
  });

  scannerTest('product details show stored values without sample history',
      (tester) async {
    await pumpApp(tester);

    scannerPlatform.emitBarcode('8901234567890');
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Product'));
    await tester.pumpAndSettle();

    expect(find.text('Galaxy A55'), findsOneWidget);
    expect(find.text('8901234567890'), findsOneWidget);
    expect(find.text('Sample product notes go here.'), findsNothing);
    expect(find.text('2023-10-25 14:00'), findsNothing);
  });
}

Product _scannerProduct() => Product(
      id: 'product-1',
      name: 'Galaxy A55',
      productType: 'general',
      sku: 'A55-NAVY',
      barcode: '8901234567890',
      purchasePrice: 85000,
      sellingPrice: 95000,
      quantity: 5,
      minStock: 2,
      createdAt: DateTime(2026, 10, 27, 12),
      updatedAt: DateTime(2026, 10, 27, 12),
    );

ProductVariant _scannerVariant() => ProductVariant(
      id: 'variant-blue',
      productId: 'product-1',
      ram: '8 GB',
      storage: '256 GB',
      color: 'Blue',
      sku: 'A55-256-BLUE',
      barcode: '8901234567890-256',
      purchasePrice: 88000,
      sellingPrice: 99000,
      quantity: 2,
      minStock: 1,
      isDefault: false,
      createdAt: DateTime(2026, 10, 27, 12),
      updatedAt: DateTime(2026, 10, 27, 12),
    );

class _FakeMobileScannerPlatform extends MobileScannerPlatform {
  final StreamController<BarcodeCapture?> _barcodes =
      StreamController<BarcodeCapture?>.broadcast();
  final StreamController<TorchState> _torch =
      StreamController<TorchState>.broadcast();
  final StreamController<double> _zoom = StreamController<double>.broadcast();
  bool _closed = false;

  @override
  Stream<BarcodeCapture?> get barcodesStream => _barcodes.stream;

  @override
  Stream<TorchState> get torchStateStream => _torch.stream;

  @override
  Stream<double> get zoomScaleStateStream => _zoom.stream;

  @override
  Widget buildCameraView() => const SizedBox.expand();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async =>
      const MobileScannerViewAttributes(
        currentTorchMode: TorchState.off,
        numberOfCameras: 1,
        size: Size(640, 480),
      );

  @override
  Future<void> stop() async {}

  @override
  Future<void> toggleTorch() async {}

  @override
  Future<void> resetZoomScale() async {}

  @override
  Future<void> setZoomScale(double zoomScale) async {}

  @override
  Future<void> updateScanWindow(Rect? window) async {}

  void emitBarcode(String value) {
    _barcodes.add(BarcodeCapture(barcodes: [Barcode(rawValue: value)]));
  }

  @override
  Future<BarcodeCapture?> analyzeImage(String path) async => null;

  @override
  Future<void> dispose() => close();

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _barcodes.close();
    await _torch.close();
    await _zoom.close();
  }
}

class _RecordingSaleService extends SaleService {
  _RecordingSaleService(super._db);

  final calls = <List<LineItemInput>>[];

  @override
  Future<String> createCashSale(
    List<LineItemInput> items,
    PaymentMethod method, {
    double discount = 0,
    String? notes,
    String? bankAccountId,
  }) async {
    calls.add(List.unmodifiable(items));
    return 'sale-1';
  }
}
