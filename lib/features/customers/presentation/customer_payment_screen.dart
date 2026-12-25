import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/dashboard/providers/dashboard_providers.dart';
import 'package:wm_app/core/widgets/bank_account_selector.dart';
import 'package:wm_app/core/widgets/payment_method_selector.dart';
import 'package:wm_app/features/customers/providers/customer_payment_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class CustomerPaymentScreen extends ConsumerStatefulWidget {
  const CustomerPaymentScreen({super.key, required this.customerId});

  final String customerId;

  @override
  ConsumerState<CustomerPaymentScreen> createState() =>
      _CustomerPaymentScreenState();
}

class _CustomerPaymentScreenState extends ConsumerState<CustomerPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();
  String? _saleId;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String? _bankAccountId;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Sale? _selectedSale(CustomerPaymentOptions options) {
    for (final sale in options.sales) {
      if (sale.id == _saleId) return sale;
    }
    return null;
  }

  String? _validateAmount(
    CustomerPaymentOptions options,
    String? input,
  ) {
    final amount = double.tryParse(input?.trim() ?? '');
    final sale = _selectedSale(options);
    if (amount == null || !amount.isFinite || amount <= 0) {
      return 'Enter an amount greater than zero.';
    }
    if (sale == null) return 'Choose a credit sale first.';
    if (amount > options.outstandingFor(sale)) {
      return 'Amount exceeds this sale’s outstanding balance.';
    }
    return null;
  }

  Future<void> _submit(CustomerPaymentOptions options) async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;
    final sale = _selectedSale(options);
    final amount = double.tryParse(_amountController.text.trim());
    if (sale == null || amount == null) return;
    if (_paymentMethod == PaymentMethod.bank && _bankAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Select a saved bank account for the transfer.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(customerPaymentServiceProvider).recordPayment(
            widget.customerId,
            sale.id,
            amount,
            _paymentMethod,
            reference: _blankToNull(_referenceController.text),
            notes: _blankToNull(_notesController.text),
            bankAccountId: _bankAccountId,
          );
      ref.invalidate(customerPaymentOptionsProvider(widget.customerId));
      ref.invalidate(transactionHistoryProvider);
      ref.invalidate(dashboardSummaryProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not record the customer payment. Please try again.';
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
    final options =
        ref.watch(customerPaymentOptionsProvider(widget.customerId));
    return Scaffold(
      appBar: AppBar(title: const Text('Record Customer Payment')),
      body: SafeArea(
        child: options.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load this customer’s open credit sales.'),
                TextButton(
                  onPressed: () => ref.invalidate(
                    customerPaymentOptionsProvider(widget.customerId),
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (data) => data.sales.isEmpty
              ? Center(
                  child: Text(
                    'No outstanding credit sales for ${data.customer.name}.',
                    textAlign: TextAlign.center,
                  ),
                )
              : Padding(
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
                                  Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            data.customer.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Total outstanding: '
                                            'PKR ${data.totalOutstanding.toStringAsFixed(2)}',
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  DropdownButtonFormField<String>(
                                    key: const ValueKey(
                                      'customer-payment-sale',
                                    ),
                                    value: data.sales.any(
                                      (sale) => sale.id == _saleId,
                                    )
                                        ? _saleId
                                        : null,
                                    decoration: const InputDecoration(
                                      labelText: 'Credit sale *',
                                      border: OutlineInputBorder(),
                                    ),
                                    items: data.sales
                                        .map(
                                          (sale) => DropdownMenuItem<String>(
                                            value: sale.id,
                                            child: Text(
                                              _saleLabel(
                                                sale,
                                                data.outstandingFor(sale),
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(growable: false),
                                    onChanged: (value) => setState(() {
                                      _saleId = value;
                                      _amountController.clear();
                                    }),
                                    validator: (value) => value == null
                                        ? 'Choose a credit sale.'
                                        : null,
                                  ),
                                  if (_selectedSale(data) case final sale?) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      'Outstanding on this sale: '
                                      'PKR ${data.outstandingFor(sale).toStringAsFixed(2)}',
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const ValueKey(
                                      'customer-payment-amount',
                                    ),
                                    controller: _amountController,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Amount received (PKR) *',
                                      border: OutlineInputBorder(),
                                    ),
                                    validator: (value) =>
                                        _validateAmount(data, value),
                                  ),
                                  const SizedBox(height: 12),
                                  PaymentMethodSelector(
                                    fieldKey: const ValueKey(
                                      'customer-payment-method',
                                    ),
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
                                    key: const ValueKey(
                                      'customer-payment-reference',
                                    ),
                                    controller: _referenceController,
                                    decoration: const InputDecoration(
                                      labelText: 'Reference (optional)',
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const ValueKey(
                                      'customer-payment-notes',
                                    ),
                                    controller: _notesController,
                                    textCapitalization:
                                        TextCapitalization.sentences,
                                    decoration: const InputDecoration(
                                      labelText: 'Notes (optional)',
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
                          key: const ValueKey('confirm-customer-payment'),
                          onPressed: _isSubmitting ? null : () => _submit(data),
                          child: Text(
                            _isSubmitting ? 'Saving…' : 'Confirm Payment',
                          ),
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

String _saleLabel(Sale sale, double outstanding) {
  final identifier = sale.receiptId ??
      (sale.id.length > 8 ? sale.id.substring(0, 8) : sale.id);
  return 'Invoice #$identifier · PKR ${outstanding.toStringAsFixed(2)} due';
}

String? _blankToNull(String value) =>
    value.trim().isEmpty ? null : value.trim();
