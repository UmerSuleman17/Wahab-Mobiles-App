import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/transaction_repository.dart';
import 'package:wm_app/features/transactions/presentation/transaction_detail_screen.dart';
import 'package:wm_app/services/customer_payment_service.dart';
import 'package:wm_app/services/supplier_payment_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late _RecordingCustomerPaymentService paymentService;
  late _RecordingSupplierPaymentService supplierPaymentService;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    paymentService = _RecordingCustomerPaymentService(database);
    supplierPaymentService = _RecordingSupplierPaymentService(database);
  });

  tearDown(() async => database.close());

  testWidgets('customer payment void requires confirmation before service call',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          transactionRepositoryProvider.overrideWithValue(
            _PaymentTransactionRepository(database),
          ),
          customerPaymentServiceProvider.overrideWithValue(paymentService),
        ],
        child: const MaterialApp(
          home: TransactionDetailScreen(transactionId: 'payment-1'),
        ),
      ),
    );
    await pumpFrames(tester);

    expect(find.text('Customer Payment'), findsOneWidget);
    await tester.tap(find.text('Void customer payment'));
    await pumpFrames(tester);

    expect(find.text('Void customer payment?'), findsOneWidget);
    expect(
      find.textContaining('The payment and receipt will remain in history.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Void payment'));
    await pumpFrames(tester);

    expect(find.text('Customer payment voided'), findsOneWidget);
    expect(paymentService.voidedPaymentId, 'payment-1');
  });

  testWidgets('cancel leaves the customer payment unchanged', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          transactionRepositoryProvider.overrideWithValue(
            _PaymentTransactionRepository(database),
          ),
          customerPaymentServiceProvider.overrideWithValue(paymentService),
        ],
        child: const MaterialApp(
          home: TransactionDetailScreen(transactionId: 'payment-1'),
        ),
      ),
    );
    await pumpFrames(tester);
    await tester.tap(find.text('Void customer payment'));
    await pumpFrames(tester);
    await tester.tap(find.text('Cancel'));
    await pumpFrames(tester);

    expect(paymentService.voidedPaymentId, isNull);
    expect(find.text('Void customer payment'), findsOneWidget);
  });

  testWidgets('supplier payment void requires confirmation before service call',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          transactionRepositoryProvider.overrideWithValue(
            _SupplierPaymentTransactionRepository(database),
          ),
          supplierPaymentServiceProvider.overrideWithValue(
            supplierPaymentService,
          ),
        ],
        child: const MaterialApp(
          home: TransactionDetailScreen(
            transactionId: 'supplier-payment-1',
          ),
        ),
      ),
    );
    await pumpFrames(tester);

    expect(find.text('Supplier Payment'), findsOneWidget);
    await tester.tap(find.text('Void supplier payment'));
    await pumpFrames(tester);

    expect(find.text('Void supplier payment?'), findsOneWidget);
    expect(
      find.textContaining(
          'The supplier balance and any cash entry will be reversed.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Void payment'));
    await pumpFrames(tester);

    expect(find.text('Supplier payment voided'), findsOneWidget);
    expect(supplierPaymentService.voidedPaymentId, 'supplier-payment-1');
  });

  testWidgets('cancel leaves the supplier payment unchanged', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(database),
          transactionRepositoryProvider.overrideWithValue(
            _SupplierPaymentTransactionRepository(database),
          ),
          supplierPaymentServiceProvider.overrideWithValue(
            supplierPaymentService,
          ),
        ],
        child: const MaterialApp(
          home: TransactionDetailScreen(
            transactionId: 'supplier-payment-1',
          ),
        ),
      ),
    );
    await pumpFrames(tester);
    await tester.tap(find.text('Void supplier payment'));
    await pumpFrames(tester);
    await tester.tap(find.text('Cancel'));
    await pumpFrames(tester);

    expect(supplierPaymentService.voidedPaymentId, isNull);
    expect(find.text('Void supplier payment'), findsOneWidget);
  });
}

Future<void> pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _PaymentTransactionRepository extends TransactionRepository {
  _PaymentTransactionRepository(super.database);

  @override
  Future<List<TransactionRecord>> getAll(TransactionFilter filter) async {
    if (filter.types.isNotEmpty &&
        !filter.types.contains(TransactionType.customerPayment)) {
      return const [];
    }
    return [
      TransactionRecord(
        id: 'payment-1',
        type: TransactionType.customerPayment,
        title: 'Customer Payment',
        amount: 20,
        date: DateTime(2026),
        paymentMethod: PaymentMethod.cash,
      ),
    ];
  }
}

class _RecordingCustomerPaymentService extends CustomerPaymentService {
  _RecordingCustomerPaymentService(super.database);

  String? voidedPaymentId;

  @override
  Future<void> voidPayment(String paymentId) async {
    voidedPaymentId = paymentId;
  }
}

class _SupplierPaymentTransactionRepository extends TransactionRepository {
  _SupplierPaymentTransactionRepository(super.database);

  @override
  Future<List<TransactionRecord>> getAll(TransactionFilter filter) async {
    if (filter.types.isNotEmpty &&
        !filter.types.contains(TransactionType.supplierPayment)) {
      return const [];
    }
    return [
      TransactionRecord(
        id: 'supplier-payment-1',
        type: TransactionType.supplierPayment,
        title: 'Supplier Payment',
        amount: 20,
        date: DateTime(2026),
        paymentMethod: PaymentMethod.cash,
        supplierId: 'supplier-1',
      ),
    ];
  }
}

class _RecordingSupplierPaymentService extends SupplierPaymentService {
  _RecordingSupplierPaymentService(super.database);

  String? voidedPaymentId;

  @override
  Future<void> voidPayment(String paymentId) async {
    voidedPaymentId = paymentId;
  }
}
