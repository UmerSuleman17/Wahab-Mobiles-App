import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/widgets/bank_account_selector.dart';
import 'package:wm_app/core/widgets/payment_method_selector.dart';
import 'package:wm_app/features/supplier_payments/providers/supplier_payment_providers.dart';
import 'package:wm_app/features/suppliers/providers/supplier_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class SupplierPaymentScreen extends ConsumerStatefulWidget {
  final String? supplierId;
  const SupplierPaymentScreen({super.key, this.supplierId});

  @override
  ConsumerState<SupplierPaymentScreen> createState() =>
      _SupplierPaymentScreenState();
}

class _SupplierPaymentScreenState extends ConsumerState<SupplierPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();
  String? _selectedSupplierId;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String? _bankAccountId;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedSupplierId = widget.supplierId;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  SupplierPaymentOption? _selectedSupplier(
    List<SupplierPaymentOption> options,
  ) {
    for (final option in options) {
      if (option.supplier.id == _selectedSupplierId) return option;
    }
    return null;
  }

  String? _validateAmount(
    List<SupplierPaymentOption> options,
    String? input,
  ) {
    final amount = double.tryParse(input?.trim() ?? '');
    final supplier = _selectedSupplier(options);
    if (amount == null || !amount.isFinite || amount <= 0) {
      return 'Enter an amount greater than zero.';
    }
    if (supplier == null) return 'Choose a supplier first.';
    if (supplier.outstanding <= 0) {
      return 'This supplier has no outstanding balance.';
    }
    if (amount > supplier.outstanding) {
      return 'Amount exceeds the supplier balance.';
    }
    return null;
  }

  Future<void> _submit(List<SupplierPaymentOption> options) async {
    if (_isSubmitting || !(_formKey.currentState?.validate() ?? false)) return;
    final supplier = _selectedSupplier(options);
    final amount = double.tryParse(_amountController.text.trim());
    if (supplier == null || amount == null) return;
    if (_paymentMethod == PaymentMethod.bank && _bankAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Select a saved bank account for the transfer.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref.read(supplierPaymentServiceProvider).recordPayment(
            supplier.supplier.id,
            amount,
            _paymentMethod,
            reference: _blankToNull(_referenceController.text),
            notes: _blankToNull(_notesController.text),
            bankAccountId: _bankAccountId,
          );
      ref.invalidate(supplierPaymentOptionsProvider);
      ref.invalidate(supplierOverviewProvider(supplier.supplier.id));
      ref.invalidate(transactionHistoryProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not record the supplier payment. Please try again.';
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
    final options = ref.watch(supplierPaymentOptionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pay Supplier')),
      body: SafeArea(
        child: options.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load suppliers and balances.'),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(supplierPaymentOptionsProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (data) => data.isEmpty
              ? const Center(
                  child: Text('Add a supplier before recording a payment.'))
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
                                  DropdownButtonFormField<String>(
                                    key: const ValueKey(
                                      'supplier-payment-supplier',
                                    ),
                                    value: data.any(
                                      (option) =>
                                          option.supplier.id ==
                                          _selectedSupplierId,
                                    )
                                        ? _selectedSupplierId
                                        : null,
                                    decoration: const InputDecoration(
                                      labelText: 'Supplier *',
                                      border: OutlineInputBorder(),
                                    ),
                                    items: data
                                        .map(
                                          (option) => DropdownMenuItem<String>(
                                            value: option.supplier.id,
                                            child: Text(option.supplier.name),
                                          ),
                                        )
                                        .toList(growable: false),
                                    onChanged: (value) => setState(() {
                                      _selectedSupplierId = value;
                                      _amountController.clear();
                                    }),
                                    validator: (value) => value == null
                                        ? 'Choose a supplier.'
                                        : null,
                                  ),
                                  const SizedBox(height: 12),
                                  if (_selectedSupplier(data)
                                      case final supplier?)
                                    Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Text(
                                          'Payable balance: PKR '
                                          '${supplier.outstanding.toStringAsFixed(2)}',
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const ValueKey(
                                      'supplier-payment-amount',
                                    ),
                                    controller: _amountController,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Amount to pay (PKR) *',
                                      border: OutlineInputBorder(),
                                    ),
                                    validator: (value) =>
                                        _validateAmount(data, value),
                                  ),
                                  const SizedBox(height: 12),
                                  PaymentMethodSelector(
                                    fieldKey: const ValueKey(
                                      'supplier-payment-method',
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
                                      'supplier-payment-reference',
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
                                      'supplier-payment-notes',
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
                          key: const ValueKey('confirm-supplier-payment'),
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

String? _blankToNull(String value) =>
    value.trim().isEmpty ? null : value.trim();
