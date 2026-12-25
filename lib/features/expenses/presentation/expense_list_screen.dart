import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/core/widgets/summary_card.dart';
import 'package:wm_app/features/expenses/providers/expense_providers.dart';

class ExpenseListScreen extends ConsumerWidget {
  const ExpenseListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenses = ref.watch(expenseHistoryProvider);
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final currency = CurrencyFormatter();

    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      body: SafeArea(
        child: expenses.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load expenses.'),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => ref.invalidate(expenseHistoryProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (records) {
            final monthTotal = roundMoney(records
                .where((expense) =>
                    !expense.isVoided &&
                    !expense.createdAt.isBefore(monthStart) &&
                    !expense.createdAt.isAfter(now))
                .fold<double>(0, (total, expense) => total + expense.amount));

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SummaryCard(
                    title: 'Total Expenses (This Month)',
                    value: currency.format(monthTotal),
                    icon: Icons.money_off,
                    color: Colors.red,
                  ),
                ),
                Expanded(
                  child: records.isEmpty
                      ? const Center(child: Text('No expenses yet'))
                      : ListView.separated(
                          itemCount: records.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final expense = records[index];
                            final purpose = expense.description.trim();
                            final reference = expense.reference?.trim();
                            final amountStyle = TextStyle(
                              color: expense.isVoided
                                  ? Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant
                                  : Theme.of(context).colorScheme.error,
                              fontWeight: FontWeight.bold,
                              decoration: expense.isVoided
                                  ? TextDecoration.lineThrough
                                  : null,
                            );

                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .errorContainer,
                                child: Icon(
                                  Icons.receipt,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onErrorContainer,
                                ),
                              ),
                              title: Text(
                                purpose.isEmpty ? 'Expense' : purpose,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${_categoryLabel(expense.category)} · '
                                    '${_paymentMethodLabel(expense.paymentMethod)} · '
                                    '${DateFormat.yMMMd().format(expense.createdAt)}',
                                  ),
                                  if (reference != null && reference.isNotEmpty)
                                    Text('Ref: $reference'),
                                  if (expense.isVoided)
                                    Text(
                                      'Voided',
                                      style: TextStyle(
                                        color:
                                            Theme.of(context).colorScheme.error,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              isThreeLine: true,
                              trailing: Text(
                                currency.format(expense.amount),
                                style: amountStyle,
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/expenses/add'),
        child: const Icon(Icons.add),
      ),
    );
  }
}

String _categoryLabel(int index) {
  if (index < 0 || index >= ExpenseCategory.values.length) {
    return 'Unknown category';
  }
  final name = ExpenseCategory.values[index].name;
  return '${name[0].toUpperCase()}${name.substring(1)}';
}

String _paymentMethodLabel(int index) {
  if (index < 0 || index >= PaymentMethod.values.length) {
    return 'Unknown method';
  }
  return PaymentMethod.values[index].label;
}
