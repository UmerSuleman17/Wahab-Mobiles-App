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
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/customers/presentation/add_edit_customer_screen.dart';
import 'package:wm_app/features/customers/presentation/customer_detail_screen.dart';
import 'package:wm_app/features/customers/presentation/customer_list_screen.dart';
import 'package:wm_app/services/customer_service.dart';
import 'package:wm_app/services/whatsapp_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late GoRouter router;
  late _RecordingWhatsAppService whatsApp;
  var databaseClosed = false;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    whatsApp = _RecordingWhatsAppService();
    databaseClosed = false;
  });

  tearDown(() async {
    if (!databaseClosed) await database.close();
  });

  Widget app({String initialLocation = '/customers'}) {
    router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/customers',
          builder: (_, __) => const CustomerListScreen(),
        ),
        GoRoute(
          path: '/customers/add',
          builder: (_, __) => const AddEditCustomerScreen(),
        ),
        GoRoute(
          path: '/customers/:id/edit',
          builder: (_, state) => AddEditCustomerScreen(
            customerId: state.pathParameters['id'],
          ),
        ),
        GoRoute(
          path: '/customers/:id',
          builder: (_, state) => CustomerDetailScreen(
            customerId: state.pathParameters['id']!,
          ),
        ),
        GoRoute(
          path: '/customers/:id/pay',
          builder: (context, state) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('finish-payment'),
                onPressed: () async {
                  await (database.update(database.sales)
                        ..where((sale) => sale.id.equals('sale-active')))
                      .write(
                    const SalesCompanion(
                      amountReceived: Value(60),
                    ),
                  );
                  if (context.mounted) context.pop();
                },
                child: const Text('Finish payment'),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        whatsAppServiceProvider.overrideWithValue(whatsApp),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  Future<void> disposeApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await database.close();
    databaseClosed = true;
  }

  Future<String> insertCustomer({
    String name = 'Ayesha Khan',
    String phone = '+92 300 1234567',
  }) =>
      CustomerService(database).create(name: name, phone: phone);

  Future<void> insertBusiness({String currency = 'PKR'}) async {
    final now = DateTime.now();
    await database.into(database.businessEntries).insert(
          BusinessEntriesCompanion.insert(
            id: 'business-1',
            name: 'Wahab Mobiles',
            phone: const Value('042 1234567'),
            currency: Value(currency),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> insertSale({
    required String id,
    required String customerId,
    required double total,
    required double received,
    bool isVoided = false,
    DateTime? dueDate,
  }) async {
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: id,
            receiptId: Value('INV-${id.toUpperCase()}'),
            customerId: Value(customerId),
            total: total,
            amountReceived: Value(received),
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: (total - received) <= 0
                ? PaymentStatus.paid.index
                : PaymentStatus.partiallyPaid.index,
            saleType: SaleType.credit.index,
            dueDate: Value(dueDate),
            isVoided: Value(isVoided),
            createdAt: DateTime.now(),
          ),
        );
  }

  testWidgets('searches saved customers and opens the actual customer ID',
      (tester) async {
    final customerId = await insertCustomer();
    await insertCustomer(name: 'Bilal Hussain', phone: '0300 555 1212');
    await insertBusiness(currency: 'USD');
    await insertSale(
      id: 'sale-active',
      customerId: customerId,
      total: 100,
      received: 40,
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Customer Name 0'), findsNothing);
    expect(find.byKey(ValueKey('customer-row-$customerId')), findsOneWidget);
    expect(find.text('USD 60.00'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('customer-search')),
      '0300 555',
    );
    await tester.pumpAndSettle();
    expect(find.text('Ayesha Khan'), findsNothing);
    expect(find.text('Bilal Hussain'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('customer-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('customer-row-$customerId')));
    await tester.pumpAndSettle();

    expect(find.text('Ayesha Khan'), findsOneWidget);
    expect(find.text('+92 300 1234567'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomerDetailScreen && widget.customerId == customerId,
      ),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('adds and edits saved customer contact details', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-customer')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('customer-name')),
      '  Sara Ahmed  ',
    );
    await tester.enterText(
      find.byKey(const ValueKey('customer-phone')),
      ' 0300 222 3333 ',
    );
    await tester.tap(find.byKey(const ValueKey('save-customer')));
    await tester.pumpAndSettle();

    var customer = (await database.select(database.customers).get()).single;
    expect(customer.name, 'Sara Ahmed');
    expect(customer.phone, '0300 222 3333');
    await tester.tap(find.byKey(ValueKey('customer-row-${customer.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-customer')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('customer-name')),
      'Sara Khan',
    );
    await tester.tap(find.byKey(const ValueKey('save-customer')));
    await tester.pumpAndSettle();

    customer = (await database.select(database.customers).get()).single;
    expect(customer.name, 'Sara Khan');
    expect(await database.select(database.auditEntries).get(), hasLength(2));
    expect(find.text('Sara Khan'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets(
      'details retain voided history and open a truthful WhatsApp draft',
      (tester) async {
    await insertBusiness();
    final customerId = await insertCustomer();
    await insertSale(
      id: 'sale-active',
      customerId: customerId,
      total: 100,
      received: 40,
      dueDate: DateTime.now().subtract(const Duration(days: 1)),
    );
    await insertSale(
      id: 'sale-voided',
      customerId: customerId,
      total: 50,
      received: 10,
      isVoided: true,
    );
    await database.into(database.customerPayments).insert(
          CustomerPaymentsCompanion.insert(
            id: 'payment-active',
            customerId: customerId,
            saleId: const Value('sale-active'),
            amount: 40,
            paymentMethod: PaymentMethod.cash.index,
            createdAt: DateTime.now(),
          ),
        );
    await database.into(database.customerPayments).insert(
          CustomerPaymentsCompanion.insert(
            id: 'payment-voided',
            customerId: customerId,
            saleId: const Value('sale-voided'),
            amount: 10,
            paymentMethod: PaymentMethod.bank.index,
            isVoided: const Value(true),
            createdAt: DateTime.now(),
          ),
        );

    await tester.pumpWidget(app(initialLocation: '/customers/$customerId'));
    await tester.pumpAndSettle();
    expect(find.text('Ayesha Khan'), findsOneWidget);
    expect(find.text('PKR 60.00'), findsWidgets);
    expect(find.text('Overdue'), findsWidgets);
    expect(find.byKey(const ValueKey('credit-sale-row-sale-active')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('credit-sale-row-sale-voided')),
        findsOneWidget);
    expect(whatsApp.calls, isEmpty);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('customer-payment-row-payment-active')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('customer-payment-row-payment-voided')),
      300,
      scrollable: find.byType(Scrollable).last,
    );

    expect(find.byKey(const ValueKey('customer-payment-row-payment-active')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('customer-payment-row-payment-voided')),
        findsOneWidget);
    expect(whatsApp.calls, isEmpty);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('send-reminder-sale-active')),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const ValueKey('send-reminder-sale-active')));
    await tester.pumpAndSettle();

    expect(whatsApp.calls, hasLength(1));
    expect(whatsApp.calls.single.phone, '+92 300 1234567');
    expect(whatsApp.calls.single.message,
        contains('Original sale amount: PKR 100.00'));
    expect(
        whatsApp.calls.single.message, contains('Amount received: PKR 40.00'));
    expect(whatsApp.calls.single.message,
        contains('Remaining balance: PKR 60.00'));
    expect(whatsApp.calls.single.message, contains('Due date:'));
    expect(whatsApp.calls.single.message,
        contains('Business contact: 042 1234567'));
    expect(await database.select(database.reminders).get(), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('refreshes the saved balance after returning from payment',
      (tester) async {
    final customerId = await insertCustomer();
    await insertSale(
      id: 'sale-active',
      customerId: customerId,
      total: 100,
      received: 40,
    );

    await tester.pumpWidget(app(initialLocation: '/customers/$customerId'));
    await tester.pumpAndSettle();
    expect(find.text('PKR 60.00'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('record-customer-payment')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('finish-payment')));
    await tester.pumpAndSettle();

    expect(find.text('PKR 40.00'), findsWidgets);
    await disposeApp(tester);
  });
}

class _RecordingWhatsAppService extends WhatsAppService {
  final calls = <({String phone, String message})>[];

  @override
  Future<bool> openWhatsApp(String phoneNumber, String message) async {
    calls.add((phone: phoneNumber, message: message));
    return true;
  }
}
