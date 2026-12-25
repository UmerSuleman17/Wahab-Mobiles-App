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
import 'package:wm_app/core/providers/bank_account_providers.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/supplier_payments/presentation/supplier_payment_screen.dart';
import 'package:wm_app/features/supplier_payments/providers/supplier_payment_providers.dart';
import 'package:wm_app/services/supplier_payment_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late List<SupplierPaymentOption> options;
  late _RecordingSupplierPaymentService payments;
  final bankAccount = BankAccount(
    id: 'bank-account-1',
    bankName: 'Example Bank',
    accountHolder: 'Shop Owner',
    maskedIdentifier: '•••• 7890',
    nickname: 'Primary',
    requiresReentry: false,
    createdAt: DateTime(2026, 10, 27),
    updatedAt: DateTime(2026, 10, 27),
  );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    final now = DateTime(2026, 10, 27);
    await database.into(database.suppliers).insert(
          SuppliersCompanion.insert(
            id: 'supplier-1',
            name: 'Test Supplier',
            createdAt: now,
          ),
        );
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: 'purchase-1',
            supplierId: 'supplier-1',
            receiptId: const Value('PUR-1001'),
            total: 100,
            amountPaid: const Value(0),
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            createdAt: now,
          ),
        );
    options = [
      SupplierPaymentOption(
        supplier: await database.select(database.suppliers).getSingle(),
        outstanding: 100,
      ),
    ];
    payments = _RecordingSupplierPaymentService();
  });

  tearDown(() async => database.close());

  test('supplier payment options load balances from the database', () async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    addTearDown(container.dispose);

    final result = await container
        .read(supplierPaymentOptionsProvider.future)
        .timeout(const Duration(seconds: 5));

    expect(result.single.supplier.name, 'Test Supplier');
    expect(result.single.outstanding, 100);
  });

  testWidgets('supplier payment records the selected noncash method',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supplierPaymentOptionsProvider.overrideWith((ref) async => options),
          bankAccountsProvider.overrideWith((ref) async => [bankAccount]),
          supplierPaymentServiceProvider.overrideWithValue(payments),
        ],
        child: const MaterialApp(
          home: SupplierPaymentScreen(supplierId: 'supplier-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final amount = find.byKey(const ValueKey('supplier-payment-amount'));
    expect(amount, findsOneWidget);
    await tester.enterText(amount, '40.00');
    await tester.enterText(
      find.byKey(const ValueKey('supplier-payment-reference')),
      'BANK-REF-1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('supplier-payment-notes')),
      'Invoice settlement',
    );

    final methodField = find.byKey(const ValueKey('supplier-payment-method'));
    await tester.ensureVisible(methodField);
    await tester.tap(methodField);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank Transfer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bank-account-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bank-account-bank-account-1')));
    await tester.pumpAndSettle();
    final submit = find.byKey(const ValueKey('confirm-supplier-payment'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(payments.calls, hasLength(1));
    expect(payments.calls.single.supplierId, 'supplier-1');
    expect(payments.calls.single.amount, 40);
    expect(payments.calls.single.method, PaymentMethod.bank);
    expect(payments.calls.single.bankAccountId, bankAccount.id);
    expect(payments.calls.single.reference, 'BANK-REF-1');
    expect(payments.calls.single.notes, 'Invoice settlement');
  });
}

class _RecordingSupplierPaymentService implements SupplierPaymentService {
  final calls = <({
    String supplierId,
    double amount,
    PaymentMethod method,
    String? reference,
    String? notes,
    String? bankAccountId,
  })>[];

  @override
  Future<String> recordPayment(
    String supplierId,
    double amount,
    PaymentMethod method, {
    String? reference,
    String? notes,
    String? bankAccountId,
  }) async {
    calls.add((
      supplierId: supplierId,
      amount: amount,
      method: method,
      reference: reference,
      notes: notes,
      bankAccountId: bankAccountId,
    ));
    return 'supplier-payment-test-1';
  }

  @override
  Future<void> voidPayment(String paymentId) async {}

  @override
  Future<double> getSupplierBalance(String supplierId) async => 100;
}
