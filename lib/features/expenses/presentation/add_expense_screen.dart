import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/widgets/bank_account_selector.dart';
import 'package:wm_app/core/widgets/payment_method_selector.dart';
import 'package:wm_app/features/expenses/providers/expense_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class AddExpenseScreen extends ConsumerStatefulWidget {
  const AddExpenseScreen({super.key});

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _purposeController = TextEditingController();
  final _referenceController = TextEditingController();
  ExpenseCategory? _category;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String? _bankAccountId;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _amountController.dispose();
    _purposeController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;

    final amount = double.tryParse(_amountController.text.trim());
    final category = _category;
    if (amount == null || category == null) return;
    if (_paymentMethod == PaymentMethod.bank && _bankAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Select a saved bank account for the transfer.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(expenseServiceProvider).recordExpense(
            category,
            amount,
            _purposeController.text.trim(),
            _paymentMethod,
            reference: _blankToNull(_referenceController.text),
            bankAccountId: _bankAccountId,
          );
      ref.invalidate(transactionHistoryProvider);
      ref.invalidate(expenseHistoryProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not save the expense. Please try again.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_isSubmitting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Add Expense')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Expanded(
                  child: AbsorbPointer(
                    absorbing: _isSubmitting,
                    child: SingleChildScrollView(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<ExpenseCategory>(
                              key: const ValueKey('expense-category'),
                              value: _category,
                              decoration: const InputDecoration(
                                labelText: 'Category *',
                                border: OutlineInputBorder(),
                              ),
                              items: ExpenseCategory.values
                                  .map(
                                    (category) =>
                                        DropdownMenuItem<ExpenseCategory>(
                                      value: category,
                                      child: Text(_categoryLabel(category)),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (value) =>
                                  setState(() => _category = value),
                              validator: (value) =>
                                  value == null ? 'Choose a category.' : null,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('expense-amount'),
                              controller: _amountController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Amount (PKR) *',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) {
                                final amount =
                                    double.tryParse(value?.trim() ?? '');
                                if (amount == null ||
                                    !amount.isFinite ||
                                    amount <= 0) {
                                  return 'Enter an amount greater than zero.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('expense-purpose'),
                              controller: _purposeController,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Purpose *',
                                border: OutlineInputBorder(),
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                      ? 'Enter the expense purpose.'
                                      : null,
                            ),
                            const SizedBox(height: 12),
                            PaymentMethodSelector(
                              fieldKey:
                                  const ValueKey('expense-payment-method'),
                              value: _paymentMethod,
                              onChanged: (value) {
                                if (value == null) return;
                                setState(() {
                                  _paymentMethod = value;
                                  if (value != PaymentMethod.bank) {
                                    _bankAccountId = null;
                                  }
                                });
                              },
                            ),
                            if (_paymentMethod == PaymentMethod.bank) ...[
                              const SizedBox(height: 12),
                              BankAccountSelector(
                                value: _bankAccountId,
                                onChanged: (id) => setState(
                                  () => _bankAccountId = id,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextFormField(
                              key: const ValueKey('expense-reference'),
                              controller: _referenceController,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                labelText: 'Reference (optional)',
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('confirm-expense'),
                    onPressed: _isSubmitting ? null : _submit,
                    child: Text(_isSubmitting ? 'Saving…' : 'Save Expense'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _categoryLabel(ExpenseCategory category) => switch (category) {
      ExpenseCategory.rent => 'Rent',
      ExpenseCategory.utilities => 'Utilities',
      ExpenseCategory.transport => 'Transport',
      ExpenseCategory.salaries => 'Salaries',
      ExpenseCategory.maintenance => 'Maintenance',
      ExpenseCategory.miscellaneous => 'Miscellaneous',
      ExpenseCategory.other => 'Other',
    };

String? _blankToNull(String value) =>
    value.trim().isEmpty ? null : value.trim();
