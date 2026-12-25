import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/cash/presentation/cash_close_screen.dart';
import 'package:wm_app/features/cash/presentation/daily_cash_screen.dart';
import 'package:wm_app/services/cash_service.dart';

void main() {
  late _RecordingCashService cash;

  setUp(() {
    cash = _RecordingCashService(_summary());
  });

  testWidgets('daily cash renders service totals and saved closing',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cashServiceProvider.overrideWithValue(cash)],
        child: const MaterialApp(home: DailyCashScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Opening Balance'), findsOneWidget);
    expect(find.text('PKR 10,000.00'), findsOneWidget);
    expect(find.text('Cash Sales (+)'), findsOneWidget);
    expect(find.text('+PKR 5,000.00'), findsOneWidget);
    expect(find.text('Customer Collections (+)'), findsOneWidget);
    expect(find.text('+PKR 1,000.00'), findsOneWidget);
    expect(find.text('Expected Closing'), findsOneWidget);
    expect(find.text('PKR 12,500.00'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('No cash entries for this day.'),
      200,
    );
    expect(find.text('No cash entries for this day.'), findsOneWidget);
    expect(find.text('PKR 12,000.00'), findsOneWidget);
    expect(find.text('−PKR 500.00'), findsNWidgets(2));
  });

  testWidgets('cash close validates, records the drawer count, and notes',
      (tester) async {
    cash = _RecordingCashService(_summary(includeClosing: false));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cashServiceProvider.overrideWithValue(cash)],
        child: MaterialApp(home: CashCloseScreen(date: _date)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PKR 12,500.00'), findsOneWidget);
    final submit = find.byKey(const ValueKey('confirm-cash-close'));
    expect(submit, findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(cash.closedDates, isEmpty);
    expect(find.text('Enter the counted cash amount.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('cash-close-actual')),
      '12000',
    );
    await tester.enterText(
      find.byKey(const ValueKey('cash-close-notes')),
      'Drawer count',
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(cash.closedDates, [_date]);
    expect(cash.actualAmounts, [12000]);
    expect(cash.notes, ['Drawer count']);
  });
}

final _date = DateTime(2026, 10, 27);

DailyCashSummary _summary({bool includeClosing = true}) => DailyCashSummary(
      date: _date,
      openingBalance: 10000,
      cashSales: 5000,
      customerCollections: 1000,
      otherIncome: 0,
      cashPurchases: 2000,
      supplierPayments: 1000,
      expenses: 500,
      withdrawals: 0,
      adjustments: 0,
      entries: const [],
      closing: includeClosing
          ? CashClosing(
              id: 'closing-1',
              businessDate: _date,
              openingBalance: 10000,
              expectedClosing: 12500,
              actualClosing: 12000,
              difference: -500,
              notes: 'Drawer count',
              createdAt: _date,
            )
          : null,
    );

class _RecordingCashService implements CashService {
  _RecordingCashService(this.summary);

  final DailyCashSummary summary;
  final closedDates = <DateTime>[];
  final actualAmounts = <double>[];
  final notes = <String?>[];

  @override
  Future<DailyCashSummary> getDailyCashSummary(DateTime date) async => summary;

  @override
  Future<void> closeDay(DateTime date, double actualAmount,
      {String? notes}) async {
    closedDates.add(DateTime(date.year, date.month, date.day));
    actualAmounts.add(actualAmount);
    this.notes.add(notes);
  }

  @override
  Future<void> addCashEntry(
    CashEntryType type,
    double amount,
    String description, {
    String? referenceId,
  }) async {}
}
