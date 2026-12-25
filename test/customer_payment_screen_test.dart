import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/customers/presentation/customer_payment_screen.dart';
import 'package:wm_app/features/customers/providers/customer_payment_providers.dart';
import 'package:wm_app/services/customer_payment_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late CustomerPaymentOptions options;
  late _RecordingCustomerPaymentService payments;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    final now = DateTime(2026, 10, 27);
    await database.into(database.customers).insert(
          CustomersCompanion.insert(
            id: 'customer-1',
            name: 'Test Customer',
            createdAt: now,
          ),
        );
    await database.into(database.sales).insert(
          SalesCompanion.insert(
            id: 'sale-credit-1',
            receiptId: const Value('INV-1001'),
            customerId: const Value('customer-1'),
            total: 100,
            amountReceived: const Value(0),
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            saleType: SaleType.credit.index,
            createdAt: now,
          ),
        );
    options = CustomerPaymentOptions(
      customer: await database.select(database.customers).getSingle(),
      sales: await database.select(database.sales).get(),
    );
    payments = _RecordingCustomerPaymentService();
  });

  tearDown(() async => database.close());

  test('customer payment options load the open sale from the database',
      () async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);

    final options = await container
        .read(customerPaymentOptionsProvider('customer-1').future)
        .timeout(const Duration(seconds: 5));

    expect(options.customer.name, 'Test Customer');
    expect(options.sales.single.receiptId, 'INV-1001');
    expect(options.totalOutstanding, 100);
  });

  testWidgets('customer collection allocates and records its selected method',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          customerPaymentOptionsProvider('customer-1')
              .overrideWith((ref) async => options),
          customerPaymentServiceProvider.overrideWithValue(payments),
        ],
        child: const MaterialApp(
          home: CustomerPaymentScreen(customerId: 'customer-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final saleField = find.byKey(const ValueKey('customer-payment-sale'));
    expect(saleField, findsOneWidget);
    await tester.tap(saleField);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('INV-1001').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('customer-payment-amount')),
      '25.00',
    );
    await tester.enterText(
      find.byKey(const ValueKey('customer-payment-reference')),
      'CARD-REF-1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('customer-payment-notes')),
      'Counter collection',
    );

    final methodField = find.byKey(const ValueKey('customer-payment-method'));
    await tester.ensureVisible(methodField);
    await tester.tap(methodField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Credit Card').last);
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('confirm-customer-payment'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(payments.calls, hasLength(1));
    expect(payments.calls.single.customerId, 'customer-1');
    expect(payments.calls.single.saleId, 'sale-credit-1');
    expect(payments.calls.single.amount, 25);
    expect(payments.calls.single.method, PaymentMethod.creditCard);
    expect(payments.calls.single.reference, 'CARD-REF-1');
    expect(payments.calls.single.notes, 'Counter collection');
  });
}

class _RecordingCustomerPaymentService implements CustomerPaymentService {
  final calls = <({
    String customerId,
    String? saleId,
    double amount,
    PaymentMethod method,
    String? reference,
    String? notes,
    String? bankAccountId,
  })>[];

  @override
  Future<String> recordPayment(
    String customerId,
    String? saleId,
    double amount,
    PaymentMethod method, {
    String? reference,
    String? notes,
    String? bankAccountId,
  }) async {
    calls.add((
      customerId: customerId,
      saleId: saleId,
      amount: amount,
      method: method,
      reference: reference,
      notes: notes,
      bankAccountId: bankAccountId,
    ));
    return 'customer-payment-test-1';
  }

  @override
  Future<void> voidPayment(String paymentId) async {}

  @override
  Future<double> getCustomerBalance(String customerId) async => 100;

  @override
  Future<List<Sale>> getOverdueReceivables() async => const [];
}
