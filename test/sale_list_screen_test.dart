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
import 'package:wm_app/features/sales/presentation/sale_list_screen.dart';
import 'package:wm_app/features/sales/providers/sale_providers.dart';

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
          builder: (context, state) => const SaleListScreen(),
        ),
        GoRoute(
          path: '/transactions/:id',
          builder: (context, state) => Scaffold(
            body: Text('Sale detail: ${state.pathParameters['id']}'),
          ),
        ),
        GoRoute(
          path: '/sales/create',
          builder: (context, state) =>
              const Scaffold(body: Text('Create cash sale destination')),
        ),
        GoRoute(
          path: '/sales/create-credit',
          builder: (context, state) =>
              const Scaffold(body: Text('Credit sale destination')),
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

  Future<void> insertCustomer(String id, String name) async {
    await database.into(database.customers).insert(
          CustomersCompanion.insert(
            id: id,
            name: name,
            createdAt: DateTime(2026, 10, 26),
          ),
        );
  }

  Future<void> insertSale({
    required String id,
    required DateTime createdAt,
    required double total,
    int saleType = 0,
    double amountReceived = 0,
    String? customerId,
    String? notes,
    bool isVoided = false,
  }) async {
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: id,
            customerId: Value(customerId),
            total: total,
            amountReceived: Value(amountReceived),
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            saleType: saleType,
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
      'shows saved sales and opens each actual transaction ID',
      (tester) => runWithCleanup(tester, () async {
            await insertCustomer('customer-1', 'Ayesha Khan');
            await insertSale(
              id: 'sale-old',
              customerId: 'customer-1',
              createdAt: DateTime(2026, 10, 25),
              total: 800,
              saleType: SaleType.credit.index,
            );
            await insertSale(
              id: 'sale-saved-id',
              customerId: 'customer-1',
              createdAt: DateTime(2026, 10, 27),
              total: 1250,
              amountReceived: 250,
              saleType: SaleType.credit.index,
            );

            await pumpList(tester);
            await tester.pumpAndSettle();

            expect(find.text('Ayesha Khan'), findsNWidgets(2));
            expect(find.text('Partially paid'), findsOneWidget);
            expect(find.text('Pending'), findsOneWidget);
            expect(find.text('PKR 1,250.00'), findsOneWidget);
            expect(
              tester
                  .getTopLeft(
                    find.byKey(const ValueKey('sale-row-sale-saved-id')),
                  )
                  .dy,
              lessThan(
                tester
                    .getTopLeft(find.byKey(const ValueKey('sale-row-sale-old')))
                    .dy,
              ),
            );

            await tester.tap(
              find.byKey(const ValueKey('sale-row-sale-saved-id')),
            );
            await tester.pumpAndSettle();
            expect(find.text('Sale detail: sale-saved-id'), findsOneWidget);
          }));

  testWidgets(
      'searches customer name, notes, and saved sale ID case-insensitively',
      (tester) => runWithCleanup(tester, () async {
            await insertCustomer('customer-1', 'North Customer');
            await insertCustomer('customer-2', 'South Customer');
            await insertSale(
              id: 'sale-1',
              customerId: 'customer-1',
              createdAt: DateTime(2026, 10, 26),
              total: 600,
              notes: 'Navy phone case',
            );
            await insertSale(
              id: 'receipt-lookup-42',
              customerId: 'customer-2',
              createdAt: DateTime(2026, 10, 27),
              total: 900,
              notes: 'Chargers',
            );

            await pumpList(tester);
            await tester.pumpAndSettle();
            final search = find.byKey(const ValueKey('sale-search'));

            await tester.enterText(search, 'north customer');
            await tester.pumpAndSettle();
            expect(find.text('North Customer'), findsOneWidget);
            expect(find.text('South Customer'), findsNothing);

            await tester.enterText(search, 'NAVY PHONE');
            await tester.pumpAndSettle();
            expect(find.text('North Customer'), findsOneWidget);
            expect(find.text('South Customer'), findsNothing);

            await tester.enterText(search, 'LOOKUP-42');
            await tester.pumpAndSettle();
            expect(find.text('South Customer'), findsOneWidget);
            expect(find.text('North Customer'), findsNothing);

            await tester.enterText(search, 'missing');
            await tester.pumpAndSettle();
            expect(find.text('No sales match your search.'), findsOneWidget);
          }));

  testWidgets(
      'shows empty and live-update states and preserves both create choices',
      (tester) => runWithCleanup(tester, () async {
            await pumpList(tester);
            await tester.pumpAndSettle();
            expect(find.text('No sales yet.'), findsOneWidget);

            await tester.tap(find.byKey(const ValueKey('sale-create')));
            await tester.pumpAndSettle();
            expect(find.text('Cash Sale'), findsOneWidget);
            expect(find.text('Credit Sale'), findsOneWidget);
            await tester.tap(find.text('Cash Sale'));
            await tester.pumpAndSettle();
            expect(find.text('Create cash sale destination'), findsOneWidget);

            router.pop();
            await tester.pumpAndSettle();
            await tester.tap(find.byKey(const ValueKey('sale-create')));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Credit Sale'));
            await tester.pumpAndSettle();
            expect(find.text('Credit sale destination'), findsOneWidget);

            router.pop();
            await tester.pumpAndSettle();
            await insertSale(
              id: 'new-cash-sale',
              createdAt: DateTime(2026, 10, 27),
              total: 420,
              saleType: SaleType.cash.index,
              amountReceived: 420,
            );
            await tester.pumpAndSettle();
            expect(find.text('Cash sale'), findsOneWidget);
            expect(find.text('Paid'), findsOneWidget);
          }));

  testWidgets(
      'retains voided sales and reports an error with retry',
      (tester) => runWithCleanup(tester, () async {
            await insertCustomer('customer-1', 'Saved Customer');
            await insertSale(
              id: 'voided-sale',
              customerId: 'customer-1',
              createdAt: DateTime(2026, 10, 27),
              total: 420,
              isVoided: true,
            );
            var attempts = 0;

            await pumpList(
              tester,
              overrides: [
                saleHistoryProvider.overrideWith((ref) {
                  attempts++;
                  if (attempts == 1) {
                    return Stream.error(StateError('temporary'));
                  }
                  return ref
                      .watch(saleRepositoryProvider)
                      .watchAllWithCustomers();
                }),
              ],
            );
            await tester.pumpAndSettle();
            expect(find.text('Could not load sales.'), findsOneWidget);

            await tester.tap(find.text('Retry'));
            await tester.pumpAndSettle();
            expect(find.text('Saved Customer'), findsOneWidget);
            expect(find.text('Voided'), findsOneWidget);
          }));
}
