import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/expenses/presentation/add_expense_screen.dart';
import 'package:wm_app/services/expense_service.dart';

void main() {
  late _RecordingExpenseService expenses;

  setUp(() => expenses = _RecordingExpenseService());

  testWidgets('expense saves purpose, reference, and selected card method',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [expenseServiceProvider.overrideWithValue(expenses)],
        child: const MaterialApp(home: AddExpenseScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final category = find.byKey(const ValueKey('expense-category'));
    expect(category, findsOneWidget);
    await tester.tap(category);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transport').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('expense-amount')),
      '125.50',
    );
    await tester.enterText(
      find.byKey(const ValueKey('expense-purpose')),
      'Courier delivery',
    );
    await tester.enterText(
      find.byKey(const ValueKey('expense-reference')),
      'TR-99',
    );

    final method = find.byKey(const ValueKey('expense-payment-method'));
    await tester.ensureVisible(method);
    await tester.tap(method);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Credit Card').last);
    await tester.pumpAndSettle();

    final save = find.byKey(const ValueKey('confirm-expense'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(expenses.calls, hasLength(1));
    expect(expenses.calls.single.category, ExpenseCategory.transport);
    expect(expenses.calls.single.amount, 125.50);
    expect(expenses.calls.single.description, 'Courier delivery');
    expect(expenses.calls.single.method, PaymentMethod.creditCard);
    expect(expenses.calls.single.reference, 'TR-99');
  });
}

class _RecordingExpenseService implements ExpenseService {
  final calls = <({
    ExpenseCategory category,
    double amount,
    String description,
    PaymentMethod method,
    String? reference,
    String? bankAccountId,
  })>[];

  @override
  Future<String> recordExpense(
    ExpenseCategory category,
    double amount,
    String description,
    PaymentMethod method, {
    String? reference,
    String? bankAccountId,
  }) async {
    calls.add((
      category: category,
      amount: amount,
      description: description,
      method: method,
      reference: reference,
      bankAccountId: bankAccountId,
    ));
    return 'expense-test-1';
  }

  @override
  Future<void> voidExpense(String expenseId) async {}
}
