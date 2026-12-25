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
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/transaction_repository.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/transactions/presentation/transaction_detail_screen.dart';
import 'package:wm_app/features/transactions/presentation/transaction_list_screen.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;

  setUp(() => database = AppDatabase(NativeDatabase.memory()));
  tearDown(() async => database.close());

  TransactionRecord record({
    required String id,
    required String title,
    required double amount,
    TransactionType type = TransactionType.sale,
    PaymentStatus status = PaymentStatus.paid,
    PaymentMethod method = PaymentMethod.cash,
    List<String> productIds = const [],
  }) {
    return TransactionRecord(
      id: id,
      type: type,
      title: title,
      amount: amount,
      date: DateTime(2026, 10, 25, 14),
      paymentMethod: method,
      status: status,
      productIds: productIds,
    );
  }

  Product catalogProduct({required String id, required String name}) {
    final createdAt = DateTime(2026, 10, 25, 10);
    return Product(
      id: id,
      name: name,
      productType: 'general',
      purchasePrice: 100,
      sellingPrice: 150,
      quantity: 2,
      minStock: 1,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
  }

  Widget app({
    required TransactionRepository repository,
    List<Product> catalog = const [],
  }) {
    final router = GoRouter(
      initialLocation: '/transactions',
      routes: [
        GoRoute(
          path: '/transactions',
          builder: (_, __) => const TransactionListScreen(),
        ),
        GoRoute(
          path: '/transactions/:id',
          builder: (_, state) => TransactionDetailScreen(
            transactionId: state.pathParameters['id']!,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    return ProviderScope(
      overrides: [
        transactionRepositoryProvider.overrideWithValue(repository),
        productListProvider.overrideWith((ref) async => catalog),
        saleLineItemsProvider.overrideWith((ref, id) async => const []),
        purchaseLineItemsProvider.overrideWith((ref, id) async => const []),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('transaction list displays repository records', (tester) async {
    final rows = [
      record(id: 'sale-0001', title: 'Sale #R-1001', amount: 1250),
    ];
    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, rows)),
    );
    await pumpFrames(tester);

    expect(find.text('Sale #R-1001'), findsOneWidget);
    expect(find.text('1,250.00'), findsOneWidget);
    expect(find.text('Cash Sale'), findsNothing);
  });

  testWidgets('transaction list uses the payment method display label',
      (tester) async {
    final rows = [
      record(
        id: 'sale-card1',
        title: 'Sale #CARD-1',
        amount: 1250,
        method: PaymentMethod.creditCard,
      ),
    ];
    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, rows)),
    );
    await pumpFrames(tester);

    expect(find.textContaining('Credit Card'), findsOneWidget);
  });

  testWidgets('empty repository shows a no-transactions state', (tester) async {
    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, const [])),
    );
    await pumpFrames(tester);

    expect(find.text('No transactions yet'), findsOneWidget);
  });

  testWidgets('search narrows persisted rows and shows an honest empty state',
      (tester) async {
    final rows = [
      record(id: 'sale-0001', title: 'Sale #R-1001', amount: 1250),
      record(id: 'sale-0002', title: 'Sale #R-2002', amount: 300),
    ];

    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, rows)),
    );
    await pumpFrames(tester);
    await tester.enterText(find.byType(TextField), 'R-2002');
    await pumpFrames(tester);

    expect(find.text('Sale #R-2002'), findsOneWidget);
    expect(find.text('Sale #R-1001'), findsNothing);

    await tester.enterText(find.byType(TextField), 'no-match');
    await pumpFrames(tester);
    expect(find.text('No matching transactions'), findsOneWidget);
  });

  testWidgets('tapping a persisted row opens its real detail', (tester) async {
    final rows = [
      record(id: 'sale-0001', title: 'Sale #R-1001', amount: 1250),
    ];

    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, rows)),
    );
    await pumpFrames(tester);
    await tester.tap(find.text('Sale #R-1001'));
    await pumpFrames(tester);

    expect(find.text('Sale #R-1001'), findsOneWidget);
    expect(find.text('sale-0001'), findsOneWidget);
    expect(find.text('1,250.00'), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.text('PKR 1500.00'), findsNothing);
  });

  testWidgets('transaction detail displays the saved card method label',
      (tester) async {
    final rows = [
      record(
        id: 'sale-card2',
        title: 'Sale #CARD-2',
        amount: 1250,
        method: PaymentMethod.creditCard,
      ),
    ];
    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, rows)),
    );
    await pumpFrames(tester);
    await tester.tap(find.text('Sale #CARD-2'));
    await pumpFrames(tester);

    expect(find.text('Credit Card'), findsOneWidget);
  });

  testWidgets('transaction filters apply type and payment status',
      (tester) async {
    final rows = [
      record(
        id: 'sale-paid1',
        title: 'Sale #R-PAID',
        amount: 1250,
      ),
      record(
        id: 'sale-pend1',
        title: 'Sale #R-PENDING',
        amount: 300,
        status: PaymentStatus.pending,
      ),
      record(
        id: 'purchase-1',
        title: 'Purchase #P-PENDING',
        amount: 900,
        type: TransactionType.purchase,
        status: PaymentStatus.pending,
      ),
    ];

    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, rows)),
    );
    await pumpFrames(tester);
    await tester.tap(find.byTooltip('Filter transactions'));
    await pumpFrames(tester);
    await tester.tap(find.text('All statuses').last);
    await pumpFrames(tester);
    await tester.tap(find.text('Pending').last);
    await pumpFrames(tester);
    await tester.tap(find.text('All types').last);
    await pumpFrames(tester);
    await tester.tap(find.text('Sale').last);
    await pumpFrames(tester);
    await tester.tap(find.text('Apply'));
    await pumpFrames(tester);

    expect(find.text('Sale #R-PENDING'), findsOneWidget);
    expect(find.text('Sale #R-PAID'), findsNothing);
    expect(find.text('Purchase #P-PENDING'), findsNothing);
  });

  testWidgets('amount filters narrow the list and clear cleanly',
      (tester) async {
    final rows = [
      record(id: 'sale-0001', title: 'Sale #R-1001', amount: 100),
      record(
        id: 'purchase-0001',
        title: 'Purchase #P-1002',
        amount: 250,
        type: TransactionType.purchase,
      ),
      record(
        id: 'expense-0001',
        title: 'Utilities expense',
        amount: 600,
        type: TransactionType.expense,
      ),
    ];

    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, rows)),
    );
    await pumpFrames(tester);
    await tester.tap(find.byTooltip('Filter transactions'));
    await pumpFrames(tester);

    final minimum = find.byKey(const ValueKey('transaction-min-amount'));
    final maximum = find.byKey(const ValueKey('transaction-max-amount'));
    expect(minimum, findsOneWidget);
    expect(maximum, findsOneWidget);
    await tester.enterText(minimum, '200');
    await tester.enterText(maximum, '500');
    await tester.tap(find.text('Apply'));
    await pumpFrames(tester);

    expect(find.text('Purchase #P-1002'), findsOneWidget);
    expect(find.text('Sale #R-1001'), findsNothing);
    expect(find.text('Utilities expense'), findsNothing);

    await tester.tap(find.byTooltip('Filter transactions'));
    await pumpFrames(tester);
    await tester.tap(find.text('Clear'));
    await pumpFrames(tester);

    expect(find.text('Sale #R-1001'), findsOneWidget);
    expect(find.text('Purchase #P-1002'), findsOneWidget);
    expect(find.text('Utilities expense'), findsOneWidget);
  });

  testWidgets('amount filter validates bounds before applying', (tester) async {
    await tester.pumpWidget(
      app(repository: _TestTransactionRepository(database, const [])),
    );
    await pumpFrames(tester);
    await tester.tap(find.byTooltip('Filter transactions'));
    await pumpFrames(tester);

    final minimum = find.byKey(const ValueKey('transaction-min-amount'));
    final maximum = find.byKey(const ValueKey('transaction-max-amount'));
    expect(minimum, findsOneWidget);
    expect(maximum, findsOneWidget);
    await tester.enterText(minimum, '500');
    await tester.enterText(maximum, '100');
    await tester.tap(find.text('Apply'));
    await pumpFrames(tester);

    expect(find.text('Maximum must be at least the minimum.'), findsOneWidget);
    expect(find.text('Filter transactions'), findsOneWidget);

    await tester.enterText(minimum, 'NaN');
    await tester.enterText(maximum, '');
    await tester.tap(find.text('Apply'));
    await pumpFrames(tester);
    expect(find.text('Enter a finite amount at least 0.'), findsOneWidget);

    await tester.enterText(minimum, '-1');
    await tester.tap(find.text('Apply'));
    await pumpFrames(tester);
    expect(find.text('Enter a finite amount at least 0.'), findsOneWidget);
  });

  testWidgets('product filter narrows rows and clear restores them',
      (tester) async {
    final rows = [
      record(
        id: 'sale-phone',
        title: 'Phone sale',
        amount: 100,
        productIds: const ['phone-1'],
      ),
      record(
        id: 'sale-case',
        title: 'Case sale',
        amount: 300,
        productIds: const ['case-1'],
      ),
      record(
        id: 'purchase-phone',
        title: 'Phone purchase',
        amount: 250,
        type: TransactionType.purchase,
        productIds: const ['phone-1'],
      ),
    ];
    final catalog = [
      catalogProduct(id: 'phone-1', name: 'Phone X'),
      catalogProduct(id: 'case-1', name: 'Phone case'),
    ];

    await tester.pumpWidget(
      app(
        repository: _TestTransactionRepository(database, rows),
        catalog: catalog,
      ),
    );
    await pumpFrames(tester);
    await tester.tap(find.byTooltip('Filter transactions'));
    await pumpFrames(tester);

    final productFilter =
        find.byKey(const ValueKey('transaction-product-filter'));
    expect(productFilter, findsOneWidget);
    await tester.tap(productFilter);
    await pumpFrames(tester);
    await tester.tap(find.text('Phone X').last);
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('transaction-min-amount')),
      '200',
    );
    await tester.tap(find.text('Apply'));
    await pumpFrames(tester);

    expect(find.text('Phone purchase'), findsOneWidget);
    expect(find.text('Phone sale'), findsNothing);
    expect(find.text('Case sale'), findsNothing);

    await tester.tap(find.byTooltip('Filter transactions'));
    await pumpFrames(tester);
    await tester.tap(find.text('Clear'));
    await pumpFrames(tester);

    expect(find.text('Phone sale'), findsOneWidget);
    expect(find.text('Phone purchase'), findsOneWidget);
    expect(find.text('Case sale'), findsOneWidget);
  });

  testWidgets('transaction list shows loading failure with retry',
      (tester) async {
    await tester.pumpWidget(
      app(repository: _FailingTransactionRepository(database)),
    );
    await pumpFrames(tester);

    expect(find.text('Could not load transactions'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}

Future<void> pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _FailingTransactionRepository extends TransactionRepository {
  _FailingTransactionRepository(super.database);

  @override
  Future<List<TransactionRecord>> getAll(TransactionFilter filter) async {
    throw StateError('Injected read failure');
  }
}

class _TestTransactionRepository extends TransactionRepository {
  _TestTransactionRepository(super.database, this.records);

  final List<TransactionRecord> records;

  @override
  Future<List<TransactionRecord>> getAll(TransactionFilter filter) async {
    return records.where((record) {
      if (filter.status != null && record.status != filter.status) return false;
      if (filter.types.isNotEmpty && !filter.types.contains(record.type)) {
        return false;
      }
      if (filter.query.isNotEmpty &&
          !record.title.toLowerCase().contains(filter.query.toLowerCase())) {
        return false;
      }
      if (filter.minAmount != null && record.amount < filter.minAmount!) {
        return false;
      }
      if (filter.maxAmount != null && record.amount > filter.maxAmount!) {
        return false;
      }
      if (filter.productId != null &&
          !record.productIds.contains(filter.productId)) {
        return false;
      }
      return true;
    }).toList();
  }
}
