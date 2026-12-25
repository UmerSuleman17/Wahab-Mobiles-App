import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/repositories/expense_repository.dart';
import 'package:wm_app/features/expenses/providers/expense_providers.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  test('expense history provider reads persisted expenses', () async {
    final database = AppDatabase(NativeDatabase.memory());
    await database.into(database.expenses).insert(
          ExpensesCompanion.insert(
            id: 'expense-1',
            category: ExpenseCategory.transport.index,
            amount: 125.50,
            description: 'Courier delivery',
            paymentMethod: PaymentMethod.bank.index,
            reference: const Value('TR-99'),
            createdAt: DateTime(2026, 10, 27),
          ),
        );
    final container = ProviderContainer(
      overrides: [
        expenseRepositoryProvider
            .overrideWithValue(ExpenseRepository(database)),
      ],
    );

    try {
      final expenses = await container.read(expenseHistoryProvider.future);

      expect(expenses, hasLength(1));
      expect(expenses.single.description, 'Courier delivery');
      expect(expenses.single.category, ExpenseCategory.transport.index);
      expect(expenses.single.paymentMethod, PaymentMethod.bank.index);
      expect(expenses.single.reference, 'TR-99');
    } finally {
      container.dispose();
      await database.close();
    }
  });
}
