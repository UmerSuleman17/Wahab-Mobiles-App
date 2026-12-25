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
import 'package:wm_app/features/suppliers/presentation/add_edit_supplier_screen.dart';
import 'package:wm_app/features/suppliers/presentation/supplier_detail_screen.dart';
import 'package:wm_app/features/suppliers/presentation/supplier_list_screen.dart';
import 'package:wm_app/services/supplier_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late GoRouter router;
  var databaseClosed = false;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    databaseClosed = false;
  });
  tearDown(() async {
    if (!databaseClosed) await database.close();
  });

  Widget app({String initialLocation = '/suppliers'}) {
    router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/suppliers',
          builder: (_, __) => const SupplierListScreen(),
        ),
        GoRoute(
          path: '/suppliers/add',
          builder: (_, __) => const AddEditSupplierScreen(),
        ),
        GoRoute(
          path: '/suppliers/:id',
          builder: (_, state) => SupplierDetailScreen(
            supplierId: state.pathParameters['id']!,
          ),
        ),
        GoRoute(
          path: '/suppliers/:id/edit',
          builder: (_, state) => AddEditSupplierScreen(
            supplierId: state.pathParameters['id'],
          ),
        ),
        GoRoute(
          path: '/suppliers/:id/pay',
          builder: (_, __) => const Scaffold(body: Text('Pay Supplier')),
        ),
        GoRoute(
          path: '/transactions/:id',
          builder: (_, state) => Scaffold(
            body: Text('Transaction ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    return ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await database.close();
    databaseClosed = true;
  }

  testWidgets('searches saved suppliers and opens the selected profile',
      (tester) async {
    final id = await SupplierService(database).create(
      name: 'Acme Parts',
      phone: '0300 1234567',
      email: 'parts@example.com',
    );
    await SupplierService(database).create(name: 'Northwind Tools');

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Supplier Name 0'), findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('supplier-search')), 'PARTS@EXAMPLE');
    await tester.pumpAndSettle();

    expect(find.byKey(ValueKey('supplier-row-$id')), findsOneWidget);
    expect(find.text('Northwind Tools'), findsNothing);
    await tester.tap(find.byKey(ValueKey('supplier-row-$id')));
    await tester.pumpAndSettle();
    expect(find.text('Acme Parts'), findsOneWidget);
    expect(find.text('parts@example.com'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('add and edit forms persist supplier contact fields',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-supplier')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('supplier-name')),
      'Acme Parts',
    );
    await tester.enterText(
      find.byKey(const ValueKey('supplier-phone')),
      '0300 1234567',
    );
    await tester.enterText(
      find.byKey(const ValueKey('supplier-email')),
      'parts@example.com',
    );
    await tester.tap(find.byKey(const ValueKey('save-supplier')));
    await tester.pumpAndSettle();

    final supplier = (await database.select(database.suppliers).get()).single;
    expect(supplier.name, 'Acme Parts');
    expect(supplier.phone, '0300 1234567');
    expect(supplier.email, 'parts@example.com');
    await tester.tap(find.byKey(ValueKey('supplier-row-${supplier.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-supplier')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('supplier-name')),
          )
          .controller!
          .text,
      'Acme Parts',
    );
    await tester.enterText(
      find.byKey(const ValueKey('supplier-name')),
      'Acme Components',
    );
    await tester.tap(find.byKey(const ValueKey('save-supplier')));
    await tester.pumpAndSettle();

    expect((await database.select(database.suppliers).get()).single.name,
        'Acme Components');
    expect(find.text('Acme Components'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('detail shows active balance and retains voided purchase history',
      (tester) async {
    final supplierId =
        await SupplierService(database).create(name: 'Historic Supplier');
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: 'purchase-active',
            supplierId: supplierId,
            total: 500,
            amountPaid: const Value(100),
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.partiallyPaid.index,
            createdAt: DateTime(2026, 10, 20),
          ),
        );
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: 'purchase-voided',
            supplierId: supplierId,
            total: 300,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            isVoided: const Value(true),
            createdAt: DateTime(2026, 10, 21),
          ),
        );

    await tester.pumpWidget(app(initialLocation: '/suppliers/$supplierId'));
    await tester.pumpAndSettle();

    expect(find.text('Historic Supplier'), findsOneWidget);
    expect(find.text('PKR 500.00'), findsNWidgets(2));
    expect(find.text('PKR 400.00'), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-row-purchase-active')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-row-purchase-voided')),
        findsOneWidget);
    expect(find.text('Voided'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('delete confirmation explains that history prevents removal',
      (tester) async {
    final supplierId =
        await SupplierService(database).create(name: 'Historic Supplier');
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: 'purchase-1',
            supplierId: supplierId,
            total: 500,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            createdAt: DateTime(2026, 10, 20),
          ),
        );

    await tester.pumpWidget(app(initialLocation: '/suppliers/$supplierId'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-supplier')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-delete-supplier')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('purchase or payment history'),
      findsOneWidget,
    );
    expect(await database.select(database.purchases).get(), hasLength(1));
    expect(await database.select(database.suppliers).get(), hasLength(1));
    await disposeApp(tester);
  });

  testWidgets('missing supplier shows a retryable load error', (tester) async {
    await tester.pumpWidget(app(initialLocation: '/suppliers/missing'));
    await tester.pumpAndSettle();

    expect(find.text('Could not load supplier.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await disposeApp(tester);
  });
}
