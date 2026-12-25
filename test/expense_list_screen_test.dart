import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/features/expenses/presentation/expense_list_screen.dart';
import 'package:wm_app/features/expenses/providers/expense_providers.dart';

void main() {
  Widget app(List<Expense> expenses) => ProviderScope(
        overrides: [
          expenseHistoryProvider.overrideWith(
            (ref) async => expenses,
          ),
        ],
        child: const MaterialApp(home: ExpenseListScreen()),
      );

  Expense expense({
    required String id,
    required double amount,
    required String purpose,
    required DateTime date,
    int category = 0,
    int paymentMethod = 0,
    bool isVoided = false,
    String? reference,
  }) =>
      Expense(
        id: id,
        category: category,
        amount: amount,
        description: purpose,
        paymentMethod: paymentMethod,
        reference: reference,
        isVoided: isVoided,
        createdAt: date,
      );

  testWidgets('shows saved expense purpose and current-month active total',
      (tester) async {
    final now = DateTime.now();
    final expenses = [
      expense(
        id: 'expense-current',
        amount: 125.50,
        purpose: 'Courier delivery',
        date: now,
        category: ExpenseCategory.transport.index,
        paymentMethod: PaymentMethod.creditCard.index,
        reference: 'TR-99',
      ),
      expense(
        id: 'expense-current-2',
        amount: 50.25,
        purpose: 'Phone repair supplies',
        date: now.subtract(const Duration(minutes: 2)),
      ),
      expense(
        id: 'expense-voided',
        amount: 300,
        purpose: 'Voided rent entry',
        date: now,
        isVoided: true,
      ),
      expense(
        id: 'expense-last-month',
        amount: 70,
        purpose: 'Prior month expense',
        date: DateTime(now.year, now.month - 1, 15),
      ),
    ];

    await tester.pumpWidget(app(expenses));
    await pumpFrames(tester);

    expect(find.text('Courier delivery'), findsOneWidget);
    expect(find.textContaining('Transport'), findsOneWidget);
    expect(find.textContaining('Credit Card'), findsOneWidget);
    expect(find.textContaining('TR-99'), findsOneWidget);
    expect(find.text('Phone repair supplies'), findsOneWidget);
    expect(find.text('Voided rent entry'), findsOneWidget);
    expect(find.text('Voided'), findsOneWidget);
    expect(find.text('Prior month expense'), findsOneWidget);
    expect(find.text('PKR 175.75'), findsOneWidget);
    expect(find.text('Electricity Bill'), findsNothing);
    expect(find.text('PKR 15,000'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows an empty state when there are no expenses',
      (tester) async {
    await tester.pumpWidget(app(const []));
    await pumpFrames(tester);

    expect(find.text('No expenses yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

Future<void> pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
