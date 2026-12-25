import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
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
import 'package:wm_app/features/purchases/presentation/purchase_list_screen.dart';
import 'package:wm_app/features/purchases/providers/purchase_providers.dart';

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
          builder: (context, state) => const PurchaseListScreen(),
        ),
        GoRoute(
          path: '/transactions/:id',
          builder: (context, state) => Scaffold(
            body: Text('Purchase detail: ${state.pathParameters['id']}'),
          ),
        ),
        GoRoute(
          path: '/purchases/create',
          builder: (context, state) =>
              const Scaffold(body: Text('Create purchase destination')),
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

  Future<void> insertSupplier(String id, String name) async {
    await database.into(database.suppliers).insert(
          SuppliersCompanion.insert(
            id: id,
            name: name,
            createdAt: DateTime(2026, 10, 26),
          ),
        );
  }

  Future<void> insertPurchase({
    required String id,
    required String supplierId,
    required DateTime createdAt,
    required double total,
    PaymentStatus status = PaymentStatus.paid,
    String? notes,
    bool isVoided = false,
  }) async {
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: id,
            supplierId: supplierId,
            total: total,
            amountPaid: Value(status == PaymentStatus.paid ? total : 0.0),
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: status.index,
            notes: Value(notes),
            isVoided: Value(isVoided),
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
      'shows saved purchase and opens its actual transaction ID',
      (tester) => runWithCleanup(tester, () async {
            await insertSupplier('supplier-old', 'Old Supplier');
            await insertSupplier('supplier-new', 'Wahab Supplier');
            await insertPurchase(
              id: 'purchase-old',
              supplierId: 'supplier-old',
              createdAt: DateTime(2026, 10, 26),
              total: 800,
              status: PaymentStatus.pending,
            );
            await insertPurchase(
              id: 'purchase-saved-id',
              supplierId: 'supplier-new',
              createdAt: DateTime(2026, 10, 27),
              total: 1250,
              status: PaymentStatus.partiallyPaid,
            );

            await pumpList(tester);
            await tester.pumpAndSettle();

            expect(find.text('Wahab Supplier'), findsOneWidget);
            expect(find.text('Old Supplier'), findsOneWidget);
            expect(find.text('Partially paid'), findsOneWidget);
            expect(find.text('Pending'), findsOneWidget);
            expect(find.text('PKR 1,250.00'), findsOneWidget);
            expect(
              tester
                  .getTopLeft(find
                      .byKey(const ValueKey('purchase-row-purchase-saved-id')))
                  .dy,
              lessThan(
                tester
                    .getTopLeft(
                        find.byKey(const ValueKey('purchase-row-purchase-old')))
                    .dy,
              ),
            );

            await tester.tap(
              find.byKey(const ValueKey('purchase-row-purchase-saved-id')),
            );
            await tester.pumpAndSettle();
            expect(find.text('Purchase detail: purchase-saved-id'),
                findsOneWidget);
          }));

  testWidgets(
      'searches supplier and note text case-insensitively',
      (tester) => runWithCleanup(tester, () async {
            await insertSupplier('supplier-1', 'North Wholesale');
            await insertSupplier('supplier-2', 'South Traders');
            await insertPurchase(
              id: 'purchase-1',
              supplierId: 'supplier-1',
              createdAt: DateTime(2026, 10, 26),
              total: 600,
              notes: 'Navy phone cases',
            );
            await insertPurchase(
              id: 'purchase-2',
              supplierId: 'supplier-2',
              createdAt: DateTime(2026, 10, 27),
              total: 900,
              notes: 'Chargers',
            );

            await pumpList(tester);
            await tester.pumpAndSettle();
            final search = find.byKey(const ValueKey('purchase-search'));

            await tester.enterText(search, 'north wholesale');
            await tester.pumpAndSettle();
            expect(find.text('North Wholesale'), findsOneWidget);
            expect(find.text('South Traders'), findsNothing);

            await tester.enterText(search, 'NAVY PHONE');
            await tester.pumpAndSettle();
            expect(find.text('North Wholesale'), findsOneWidget);
            expect(find.text('South Traders'), findsNothing);

            await tester.enterText(search, 'not found');
            await tester.pumpAndSettle();
            expect(
                find.text('No purchases match your search.'), findsOneWidget);
          }));

  testWidgets(
      'shows an empty state and preserves the create action',
      (tester) => runWithCleanup(tester, () async {
            await pumpList(tester);
            await tester.pumpAndSettle();
            expect(find.text('No purchases yet.'), findsOneWidget);

            await tester.tap(find.byKey(const ValueKey('purchase-create')));
            await tester.pumpAndSettle();
            expect(find.text('Create purchase destination'), findsOneWidget);
          }));

  testWidgets(
      'updates live and retains voided purchases visibly',
      (tester) => runWithCleanup(tester, () async {
            await insertSupplier('supplier-1', 'Saved Supplier');
            await pumpList(tester);
            await tester.pumpAndSettle();
            expect(find.text('No purchases yet.'), findsOneWidget);

            await insertPurchase(
              id: 'voided-purchase',
              supplierId: 'supplier-1',
              createdAt: DateTime(2026, 10, 27),
              total: 420,
              status: PaymentStatus.paid,
              isVoided: true,
            );
            await tester.pumpAndSettle();

            expect(find.text('Saved Supplier'), findsOneWidget);
            expect(find.text('Voided'), findsOneWidget);
          }));

  testWidgets(
      'shows an error and retries purchase loading',
      (tester) => runWithCleanup(tester, () async {
            await insertSupplier('supplier-1', 'Saved Supplier');
            await insertPurchase(
              id: 'saved-purchase',
              supplierId: 'supplier-1',
              createdAt: DateTime(2026, 10, 27),
              total: 420,
            );
            var attempts = 0;

            await pumpList(
              tester,
              overrides: [
                purchaseHistoryProvider.overrideWith((ref) {
                  attempts++;
                  if (attempts == 1) {
                    return Stream.error(StateError('temporary'));
                  }
                  return ref
                      .watch(purchaseRepositoryProvider)
                      .watchAllWithSuppliers();
                }),
              ],
            );
            await tester.pumpAndSettle();
            expect(find.text('Could not load purchases.'), findsOneWidget);

            await tester.tap(find.text('Retry'));
            await tester.pumpAndSettle();
            expect(find.text('Saved Supplier'), findsOneWidget);
          }));
}
