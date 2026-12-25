import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/receipts/presentation/receipt_detail_screen.dart';
import 'package:wm_app/features/receipts/providers/receipt_pdf_actions_provider.dart';
import 'package:wm_app/features/receipts/providers/receipt_providers.dart';
import 'package:wm_app/services/purchase_service.dart';
import 'package:wm_app/services/product_variant_service.dart';
import 'package:wm_app/services/receipt_service.dart';
import 'support/receipt_test_fixture.dart';

void main() {
  late ReceiptTestFixture fixture;
  late AppDatabase database;
  late String receiptId;
  late ReceiptData? receiptData;

  setUp(() async {
    fixture = await createReceiptTestFixture();
    database = fixture.database;
    receiptId = fixture.receiptId;
    receiptData = fixture.data;
  });

  tearDown(() => fixture.database.close());

  test('loads the exact saved variant for a sale receipt', () async {
    final receiptData =
        await ReceiptService(database).getReceiptData(receiptId);

    expect(receiptData?.items.single.variant?.id, 'phone-1-navy');
  });

  test('sale receipt variant identity cannot change after it is recorded',
      () async {
    await expectLater(
      ProductVariantService(database).update(
        productId: 'phone-1',
        variantId: 'phone-1-navy',
        input: const ProductVariantInput(
          ram: '8 GB',
          storage: '256 GB',
          color: 'Black',
          sku: 'A55-8-256-NAVY',
          purchasePrice: 110,
          sellingPrice: 150,
          minStock: 5,
        ),
      ),
      throwsA(isA<ValidationException>()),
    );

    final data = await ReceiptService(database).getReceiptData(receiptId);
    expect(data?.items.single.variant?.color, 'Navy');
  });

  test('receipt provider returns saved data from the selected database',
      () async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);

    final receiptData =
        await container.read(receiptDataProvider(receiptId).future);

    expect(receiptData?.items.single.variant?.id, 'phone-1-navy');
  });

  test('loads the exact saved variant for a purchase receipt', () async {
    await database.into(database.suppliers).insert(
          SuppliersCompanion.insert(
            id: 'supplier-1',
            name: 'Phone Supplier',
            createdAt: DateTime(2026, 10, 27),
          ),
        );
    final purchaseId = await PurchaseService(database).createPurchase(
      'supplier-1',
      const [
        LineItemInput(
          productId: 'phone-1',
          variantId: 'phone-1-navy',
          quantity: 1,
          unitPrice: 110,
        ),
      ],
      PaymentMethod.cash,
      PaymentStatus.paid,
    );
    final receipt = await (database.select(database.receipts)
          ..where((row) => row.transactionId.equals(purchaseId)))
        .getSingle();

    final data = await ReceiptService(database).getReceiptData(receipt.id);

    expect(data?.items.single.variant?.id, 'phone-1-navy');
  });

  testWidgets('shows saved receipt and exact variant instead of sample data',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptDataProvider(receiptId)
              .overrideWith((ref) async => receiptData),
        ],
        child: MaterialApp(
          home: ReceiptDetailScreen(receiptId: receiptId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Wahab Mobiles'), findsOneWidget);
    expect(find.text('Galaxy A55'), findsOneWidget);
    expect(find.text('Credit Card'), findsOneWidget);
    expect(
      find.text('8 GB · 256 GB · Navy · SKU A55-8-256-NAVY'),
      findsOneWidget,
    );
    expect(find.text('Product A'), findsNothing);
  });

  testWidgets('offers print and share actions for a loaded saved receipt',
      (tester) async {
    final actions = _RecordingReceiptPdfActions();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptDataProvider(receiptId)
              .overrideWith((ref) async => receiptData),
          receiptPdfActionsProvider.overrideWithValue(actions),
        ],
        child: MaterialApp(
          home: ReceiptDetailScreen(receiptId: receiptId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Print / Save PDF'), findsOneWidget);
    expect(find.byTooltip('Share PDF'), findsOneWidget);
  });

  testWidgets('hides PDF actions until saved receipt data has loaded',
      (tester) async {
    final completer = Completer<ReceiptData?>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptDataProvider(receiptId)
              .overrideWith((ref) => completer.future),
          receiptPdfActionsProvider
              .overrideWithValue(_RecordingReceiptPdfActions()),
        ],
        child: MaterialApp(
          home: ReceiptDetailScreen(receiptId: receiptId),
        ),
      ),
    );

    expect(find.byTooltip('Print / Save PDF'), findsNothing);
    expect(find.byTooltip('Share PDF'), findsNothing);

    completer.complete(receiptData);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Print / Save PDF'), findsOneWidget);
    expect(find.byTooltip('Share PDF'), findsOneWidget);
  });

  testWidgets('invokes injected PDF actions without a success claim or writes',
      (tester) async {
    final actions = _RecordingReceiptPdfActions()
      ..printResult = ReceiptPdfActionResult.cancelled
      ..shareResult = ReceiptPdfActionResult.cancelled;
    final savedBefore = await tester.runAsync(
      () => ReceiptService(database).getReceiptData(receiptId),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptDataProvider(receiptId)
              .overrideWith((ref) async => receiptData),
          receiptPdfActionsProvider.overrideWithValue(actions),
        ],
        child: MaterialApp(
          home: ReceiptDetailScreen(receiptId: receiptId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Print / Save PDF'));
    await tester.pumpAndSettle();
    expect(actions.printed, same(receiptData));
    expect(find.textContaining('Could not'), findsNothing);
    expect(find.textContaining('Shared'), findsNothing);

    await tester.tap(find.byTooltip('Share PDF'));
    await tester.pumpAndSettle();
    expect(actions.shared, same(receiptData));
    expect(actions.sharePositionOrigin, isNotNull);
    expect(actions.sharePositionOrigin!.isEmpty, isFalse);
    expect(find.textContaining('Could not'), findsNothing);
    expect(find.textContaining('Shared'), findsNothing);

    final savedAfter = await tester.runAsync(
      () => ReceiptService(database).getReceiptData(receiptId),
    );
    expect(savedAfter?.receipt.total, savedBefore?.receipt.total);
    expect(savedAfter?.items.single.variant?.id, 'phone-1-navy');
  });

  testWidgets('shows a recoverable print error', (tester) async {
    final actions = _RecordingReceiptPdfActions()
      ..printError = StateError('printing unavailable');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptDataProvider(receiptId)
              .overrideWith((ref) async => receiptData),
          receiptPdfActionsProvider.overrideWithValue(actions),
        ],
        child: MaterialApp(
          home: ReceiptDetailScreen(receiptId: receiptId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Print / Save PDF'));
    await tester.pump();
    expect(
      find.text('Could not prepare or open the PDF. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('explains when browser PDF sharing is unavailable',
      (tester) async {
    final actions = _RecordingReceiptPdfActions()
      ..shareError = const ReceiptPdfShareUnavailableException();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptDataProvider(receiptId)
              .overrideWith((ref) async => receiptData),
          receiptPdfActionsProvider.overrideWithValue(actions),
        ],
        child: MaterialApp(
          home: ReceiptDetailScreen(receiptId: receiptId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Share PDF'));
    await tester.pump();
    expect(
      find.text(
        'This browser cannot share PDFs. Use Print / Save PDF to save a copy.',
      ),
      findsOneWidget,
    );
  });
}

class _RecordingReceiptPdfActions implements ReceiptPdfActions {
  ReceiptPdfActionResult printResult = ReceiptPdfActionResult.completed;
  ReceiptPdfActionResult shareResult = ReceiptPdfActionResult.completed;
  Object? printError;
  Object? shareError;
  ReceiptData? printed;
  ReceiptData? shared;
  Rect? sharePositionOrigin;

  @override
  Future<ReceiptPdfActionResult> printReceipt(ReceiptData data) async {
    printed = data;
    if (printError case final error?) throw error;
    return printResult;
  }

  @override
  Future<ReceiptPdfActionResult> shareReceipt(ReceiptData data,
      {Rect? sharePositionOrigin}) async {
    shared = data;
    this.sharePositionOrigin = sharePositionOrigin;
    if (shareError case final error?) throw error;
    return shareResult;
  }
}
