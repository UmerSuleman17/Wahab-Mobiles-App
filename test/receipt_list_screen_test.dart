import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/features/receipts/presentation/receipt_list_screen.dart';
import 'package:wm_app/features/receipts/providers/receipt_providers.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late GoRouter router;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const ReceiptListScreen(),
        ),
        GoRoute(
          path: '/receipts/:id',
          builder: (context, state) => Scaffold(
            body: Text('Receipt detail: ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );
  });

  Future<void> cleanup(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    router.dispose();
    await database.close();
  }

  Future<void> runWithCleanup(
    WidgetTester tester,
    Future<void> Function() testBody,
  ) async {
    try {
      await testBody();
    } finally {
      await cleanup(tester);
    }
  }

  Future<void> insertReceipt({
    required String id,
    required String number,
    required DateTime createdAt,
    double total = 1500,
    ReceiptType type = ReceiptType.sale,
  }) async {
    final transactionId = 'transaction-$id';
    switch (type) {
      case ReceiptType.sale:
        await database.into(database.sales).insert(SalesCompanion.insert(
              id: transactionId,
              total: total,
              paymentMethod: PaymentMethod.cash.index,
              paymentStatus: PaymentStatus.paid.index,
              saleType: SaleType.cash.index,
              createdAt: createdAt,
            ));
        break;
      case ReceiptType.purchase:
        final supplierId = 'supplier-$id';
        await database.into(database.suppliers).insert(
              SuppliersCompanion.insert(
                id: supplierId,
                name: supplierId,
                createdAt: createdAt,
              ),
            );
        await database.into(database.purchases).insert(
              PurchasesCompanion.insert(
                id: transactionId,
                supplierId: supplierId,
                total: total,
                paymentMethod: PaymentMethod.cash.index,
                paymentStatus: PaymentStatus.paid.index,
                createdAt: createdAt,
              ),
            );
        break;
      case ReceiptType.supplierPayment:
        final supplierId = 'supplier-$id';
        await database.into(database.suppliers).insert(
              SuppliersCompanion.insert(
                id: supplierId,
                name: supplierId,
                createdAt: createdAt,
              ),
            );
        await database.into(database.supplierPayments).insert(
              SupplierPaymentsCompanion.insert(
                id: transactionId,
                supplierId: supplierId,
                amount: total,
                paymentMethod: PaymentMethod.cash.index,
                createdAt: createdAt,
              ),
            );
        break;
      case ReceiptType.customerPayment:
        final customerId = 'customer-$id';
        await database.into(database.customers).insert(
              CustomersCompanion.insert(
                id: customerId,
                name: customerId,
                createdAt: createdAt,
              ),
            );
        await database.into(database.customerPayments).insert(
              CustomerPaymentsCompanion.insert(
                id: transactionId,
                customerId: customerId,
                amount: total,
                paymentMethod: PaymentMethod.cash.index,
                createdAt: createdAt,
              ),
            );
        break;
    }
    await database.into(database.receipts).insert(
          ReceiptsCompanion.insert(
            id: id,
            receiptNumber: number,
            transactionId: transactionId,
            type: type.index,
            total: total,
            createdAt: createdAt,
          ),
        );
  }

  Future<void> pumpList(
    WidgetTester tester, {
    List<Override> overrides = const [],
  }) {
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          ...overrides,
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
  }

  testWidgets(
      'shows saved receipts newest first and opens the saved ID',
      (tester) => runWithCleanup(tester, () async {
            await insertReceipt(
              id: 'old-id',
              number: 'WM-20261026-0001',
              createdAt: DateTime(2026, 10, 26),
            );
            await insertReceipt(
              id: 'saved-id',
              number: 'WM-20261027-0001',
              createdAt: DateTime(2026, 10, 27),
              total: 1750,
              type: ReceiptType.purchase,
            );

            await pumpList(tester);
            await tester.pumpAndSettle();

            expect(find.text('WM-20261027-0001'), findsOneWidget);
            expect(find.text('WM-20261026-0001'), findsOneWidget);
            expect(find.text('Purchase'), findsOneWidget);
            expect(find.text('PKR 1,750.00'), findsOneWidget);
            expect(
              tester
                  .getTopLeft(
                      find.byKey(const ValueKey('receipt-row-saved-id')))
                  .dy,
              lessThan(
                tester
                    .getTopLeft(
                        find.byKey(const ValueKey('receipt-row-old-id')))
                    .dy,
              ),
            );

            await tester
                .tap(find.byKey(const ValueKey('receipt-row-saved-id')));
            await tester.pumpAndSettle();
            expect(find.text('Receipt detail: saved-id'), findsOneWidget);
          }));

  testWidgets(
      'searches receipt numbers and shows a no-match state',
      (tester) => runWithCleanup(tester, () async {
            await insertReceipt(
              id: 'saved-id',
              number: 'WM-20261027-0001',
              createdAt: DateTime(2026, 10, 27),
            );

            await pumpList(tester);
            await tester.pumpAndSettle();
            await tester.enterText(
                find.byKey(const ValueKey('receipt-search')), 'wm-20261027');
            await tester.pumpAndSettle();
            expect(find.text('WM-20261027-0001'), findsOneWidget);

            await tester.enterText(
                find.byKey(const ValueKey('receipt-search')), 'missing');
            await tester.pumpAndSettle();
            expect(find.text('No receipts match your search.'), findsOneWidget);
            expect(find.text('WM-20261027-0001'), findsNothing);
          }));

  testWidgets(
      'shows a truthful empty state',
      (tester) => runWithCleanup(tester, () async {
            await pumpList(tester);
            await tester.pumpAndSettle();

            expect(find.text('No receipts yet.'), findsOneWidget);
          }));

  testWidgets(
      'receipt history updates when a receipt is saved',
      (tester) => runWithCleanup(tester, () async {
            await pumpList(tester);
            await tester.pumpAndSettle();
            expect(find.text('No receipts yet.'), findsOneWidget);

            await insertReceipt(
              id: 'new-id',
              number: 'WM-20261027-0002',
              createdAt: DateTime(2026, 10, 27, 12),
            );
            await tester.pumpAndSettle();

            expect(find.text('WM-20261027-0002'), findsOneWidget);
          }));

  testWidgets(
      'shows an error and retries receipt loading',
      (tester) => runWithCleanup(tester, () async {
            await insertReceipt(
              id: 'saved-id',
              number: 'WM-20261027-0001',
              createdAt: DateTime(2026, 10, 27),
            );
            var attempts = 0;

            await pumpList(
              tester,
              overrides: [
                receiptHistoryProvider.overrideWith((ref) {
                  attempts++;
                  if (attempts == 1) {
                    return Stream.error(StateError('temporary'));
                  }
                  return ref.watch(receiptRepositoryProvider).watchAll();
                }),
              ],
            );
            await tester.pumpAndSettle();
            expect(find.text('Could not load receipts.'), findsOneWidget);

            await tester.tap(find.text('Retry'));
            await tester.pumpAndSettle();
            expect(find.text('WM-20261027-0001'), findsOneWidget);
          }));
}
