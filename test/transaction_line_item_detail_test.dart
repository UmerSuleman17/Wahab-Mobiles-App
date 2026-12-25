import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/transactions/presentation/transaction_detail_screen.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

void main() {
  testWidgets('sale transaction detail includes its saved line items',
      (tester) async {
    const transactionId = 'sale-line-test';
    final record = TransactionRecord(
      id: transactionId,
      type: TransactionType.sale,
      title: 'Sale #R-1001',
      amount: 150,
      date: DateTime(2026, 10, 27),
    );
    final lines = [lineItem()];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          transactionRecordProvider(transactionId)
              .overrideWith((ref) async => record),
          saleLineItemsProvider(transactionId)
              .overrideWith((ref) async => lines),
        ],
        child: const MaterialApp(
          home: TransactionDetailScreen(transactionId: transactionId),
        ),
      ),
    );
    await pumpFrames(tester);

    expect(find.text('Line items'), findsOneWidget);
    expect(find.text('Galaxy A55'), findsOneWidget);
    expect(
      find.text('8 GB · 256 GB · Navy · SKU A55-8-256-NAVY'),
      findsOneWidget,
    );
    expect(find.text('1 × 150.00'), findsOneWidget);
    expect(find.text('150.00'), findsNWidgets(2));
  });

  testWidgets('purchase transaction detail includes its saved line items',
      (tester) async {
    const transactionId = 'purchase-line-test';
    final record = TransactionRecord(
      id: transactionId,
      type: TransactionType.purchase,
      title: 'Purchase #P-1001',
      amount: 100,
      date: DateTime(2026, 10, 27),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          transactionRecordProvider(transactionId)
              .overrideWith((ref) async => record),
          purchaseLineItemsProvider(transactionId)
              .overrideWith((ref) async => [lineItem(unitPrice: 100)]),
        ],
        child: const MaterialApp(
          home: TransactionDetailScreen(transactionId: transactionId),
        ),
      ),
    );
    await pumpFrames(tester);

    expect(find.text('Line items'), findsOneWidget);
    expect(find.text('Galaxy A55'), findsOneWidget);
    expect(find.text('1 × 100.00'), findsOneWidget);
    expect(find.text('100.00'), findsNWidgets(2));
  });
}

LineItemView lineItem({double unitPrice = 150}) {
  final now = DateTime(2026, 10, 27);
  return LineItemView(
    productId: 'product-1',
    productName: 'Galaxy A55',
    variant: ProductVariant(
      id: 'variant-navy',
      productId: 'product-1',
      ram: '8 GB',
      storage: '256 GB',
      color: 'Navy',
      sku: 'A55-8-256-NAVY',
      purchasePrice: 100,
      sellingPrice: 150,
      quantity: 1,
      minStock: 1,
      isDefault: false,
      createdAt: now,
      updatedAt: now,
    ),
    quantity: 1,
    unitPrice: unitPrice,
    total: unitPrice,
  );
}

Future<void> pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
