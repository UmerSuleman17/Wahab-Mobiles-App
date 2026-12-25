import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/widgets/bank_account_selector.dart';
import 'package:wm_app/core/widgets/payment_method_selector.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/purchases/presentation/purchase_line_items_editor.dart';
import 'package:wm_app/features/suppliers/providers/supplier_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class CreatePurchaseScreen extends ConsumerStatefulWidget {
  const CreatePurchaseScreen({super.key});

  @override
  ConsumerState<CreatePurchaseScreen> createState() =>
      _CreatePurchaseScreenState();
}

class _CreatePurchaseScreenState extends ConsumerState<CreatePurchaseScreen> {
  final _discountController = TextEditingController(text: '0');
  final _amountPaidController = TextEditingController();
  final _notesController = TextEditingController();
  List<PurchaseLineEntry> _lines = const [];
  String? _supplierId;
  String? _supplierError;
  PaymentStatus _paymentStatus = PaymentStatus.paid;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String? _bankAccountId;
  String? _formError;
  bool _isSubmitting = false;

  double get _subtotal => roundMoney(
        _lines.fold<double>(0, (sum, line) => sum + line.total),
      );

  @override
  void dispose() {
    _discountController.dispose();
    _amountPaidController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final missingSupplier = _supplierId == null;
    final missingLines = _lines.isEmpty;
    setState(() {
      _formError = missingLines ? 'Add at least one purchase item.' : null;
      _supplierError = missingSupplier ? 'Select a supplier.' : null;
    });
    if (missingSupplier || missingLines) return;

    final discount = _parseDiscount(_discountController.text, _subtotal);
    if (discount.error != null) {
      setState(() => _formError = discount.error);
      return;
    }

    final total = roundMoney(_subtotal - discount.amount!);
    final amountPaid = _parseAmountPaid(
      _amountPaidController.text,
      _paymentStatus,
      total,
    );
    if (amountPaid.error != null) {
      setState(() => _formError = amountPaid.error);
      return;
    }
    if (_paymentMethod == PaymentMethod.bank &&
        amountPaid.amount! > 0 &&
        _bankAccountId == null) {
      setState(
          () => _formError = 'Select a saved bank account for the transfer.');
      return;
    }

    final supplierId = _supplierId!;
    final submittedLines = List<PurchaseLineEntry>.unmodifiable(_lines);
    final submittedProductIds =
        submittedLines.map((line) => line.input.productId).toSet();
    final notes = _notesController.text.trim();

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      await ref.read(purchaseServiceProvider).createPurchase(
            supplierId,
            submittedLines.map((line) => line.input).toList(growable: false),
            _paymentMethod,
            _paymentStatus,
            discount: discount.amount!,
            amountPaid: amountPaid.amount!,
            notes: notes.isEmpty ? null : notes,
            bankAccountId: _bankAccountId,
          );

      ref.invalidate(productListProvider);
      ref.invalidate(productSuppliersProvider);
      ref.invalidate(supplierOverviewProvider(supplierId));
      ref.invalidate(transactionHistoryProvider);
      for (final productId in submittedProductIds) {
        ref.invalidate(productByIdProvider(productId));
        ref.invalidate(productVariantsProvider(productId));
        ref.invalidate(productStockHistoryProvider(productId));
      }
      if (mounted) {
        setState(() => _isSubmitting = false);
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) Navigator.of(context).pop();
      }
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not save the purchase. Please try again.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted && _isSubmitting) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final discount = _parseDiscount(_discountController.text, _subtotal);
    final total = discount.error == null
        ? roundMoney(_subtotal - discount.amount!)
        : null;
    final suppliers = ref.watch(productSuppliersProvider);

    return PopScope<Object?>(
      canPop: !_isSubmitting,
      child: Scaffold(
        appBar: AppBar(title: const Text('New Purchase')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Expanded(
                  child: AbsorbPointer(
                    key: const ValueKey('purchase-form-body'),
                    absorbing: _isSubmitting,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          suppliers.when(
                            loading: () => const InputDecorator(
                              decoration:
                                  InputDecoration(labelText: 'Supplier *'),
                              child: LinearProgressIndicator(),
                            ),
                            error: (error, stack) => Row(
                              children: [
                                const Expanded(
                                  child: Text('Could not load suppliers.'),
                                ),
                                IconButton(
                                  key:
                                      const ValueKey('purchase-supplier-retry'),
                                  tooltip: 'Retry',
                                  onPressed: () =>
                                      ref.invalidate(productSuppliersProvider),
                                  icon: const Icon(Icons.refresh),
                                ),
                              ],
                            ),
                            data: (items) => items.isEmpty
                                ? InputDecorator(
                                    decoration: InputDecoration(
                                      labelText: 'Supplier *',
                                      errorText: _supplierError,
                                    ),
                                    child: const Text(
                                      'No suppliers available. Add a supplier first.',
                                    ),
                                  )
                                : DropdownButtonFormField<String>(
                                    key: const ValueKey(
                                      'purchase-supplier-selector',
                                    ),
                                    value: items.any(
                                      (supplier) => supplier.id == _supplierId,
                                    )
                                        ? _supplierId
                                        : null,
                                    decoration: InputDecoration(
                                      labelText: 'Supplier *',
                                      errorText: _supplierError,
                                    ),
                                    items: items
                                        .map(
                                          (supplier) => DropdownMenuItem(
                                            value: supplier.id,
                                            child: Text(supplier.name),
                                          ),
                                        )
                                        .toList(growable: false),
                                    onChanged: (value) {
                                      setState(() {
                                        _supplierId = value;
                                        _supplierError = null;
                                      });
                                    },
                                  ),
                          ),
                          const SizedBox(height: 16),
                          PurchaseLineItemsEditor(
                            lines: _lines,
                            onChanged: (lines) => setState(() {
                              _lines = lines;
                              _formError = null;
                            }),
                          ),
                          const Divider(height: 32),
                          TextField(
                            key: const ValueKey('purchase-discount'),
                            controller: _discountController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Discount (PKR)',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() => _formError = null),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<PaymentStatus>(
                            key: const ValueKey('purchase-payment-status'),
                            value: _paymentStatus,
                            decoration: const InputDecoration(
                              labelText: 'Payment status *',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: PaymentStatus.paid,
                                child: Text('Paid'),
                              ),
                              DropdownMenuItem(
                                value: PaymentStatus.partiallyPaid,
                                child: Text('Partially paid'),
                              ),
                              DropdownMenuItem(
                                value: PaymentStatus.pending,
                                child: Text('Pending'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              setState(() {
                                _paymentStatus = value;
                                if (value == PaymentStatus.pending) {
                                  _paymentMethod = PaymentMethod.cash;
                                  _bankAccountId = null;
                                }
                                _formError = null;
                              });
                            },
                          ),
                          if (_paymentStatus ==
                              PaymentStatus.partiallyPaid) ...[
                            const SizedBox(height: 12),
                            TextField(
                              key: const ValueKey('purchase-amount-paid'),
                              controller: _amountPaidController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Amount paid (PKR) *',
                                border: OutlineInputBorder(),
                              ),
                              onChanged: (_) =>
                                  setState(() => _formError = null),
                            ),
                          ],
                          const SizedBox(height: 12),
                          if (_paymentStatus == PaymentStatus.pending)
                            const InputDecorator(
                              key: ValueKey('purchase-payment-method-not-paid'),
                              decoration: InputDecoration(
                                labelText: 'Payment method',
                                border: OutlineInputBorder(),
                              ),
                              child: Text('No payment yet'),
                            )
                          else
                            PaymentMethodSelector(
                              fieldKey: const ValueKey(
                                'purchase-payment-method',
                              ),
                              value: _paymentMethod,
                              onChanged: (method) {
                                if (method == null) return;
                                setState(() {
                                  _paymentMethod = method;
                                  if (method != PaymentMethod.bank) {
                                    _bankAccountId = null;
                                  }
                                  _formError = null;
                                });
                              },
                            ),
                          if (_paymentMethod == PaymentMethod.bank &&
                              _paymentStatus != PaymentStatus.pending) ...[
                            const SizedBox(height: 12),
                            BankAccountSelector(
                              value: _bankAccountId,
                              onChanged: (id) => setState(() {
                                _bankAccountId = id;
                                _formError = null;
                              }),
                            ),
                          ],
                          const SizedBox(height: 12),
                          TextField(
                            key: const ValueKey('purchase-notes'),
                            controller: _notesController,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Notes (optional)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _SummaryRow(label: 'Subtotal', amount: _subtotal),
                          const SizedBox(height: 4),
                          _SummaryRow(
                            label: 'Discount',
                            amount: discount.amount,
                          ),
                          const Divider(height: 20),
                          _SummaryRow(
                            label: 'Total',
                            amount: total,
                            isTotal: true,
                          ),
                          if (_formError case final message?) ...[
                            const SizedBox(height: 8),
                            Text(
                              message,
                              key: const ValueKey('purchase-form-error'),
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('confirm-purchase'),
                    onPressed: _isSubmitting ? null : _submit,
                    child: Text(_isSubmitting ? 'Saving…' : 'Confirm Purchase'),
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

({double? amount, String? error}) _parseDiscount(
  String input,
  double subtotal,
) {
  final value = input.trim().isEmpty ? 0.0 : double.tryParse(input.trim());
  if (value == null || !value.isFinite || value < 0) {
    return (
      amount: null,
      error: 'Enter a valid discount amount of zero or more.',
    );
  }

  final normalized = roundMoney(value);
  if (value > 0 && normalized == 0) {
    return (amount: null, error: 'Discount must be at least PKR 0.01.');
  }
  if (normalized >= subtotal) {
    return (amount: null, error: 'Discount must be less than subtotal.');
  }
  return (amount: normalized, error: null);
}

({double? amount, String? error}) _parseAmountPaid(
  String input,
  PaymentStatus status,
  double total,
) {
  if (status == PaymentStatus.paid) {
    return (amount: total, error: null);
  }
  if (status == PaymentStatus.pending) {
    return (amount: 0, error: null);
  }

  final value = double.tryParse(input.trim());
  if (value == null || !value.isFinite || value <= 0) {
    return (
      amount: null,
      error: 'Enter a partial payment greater than zero.',
    );
  }
  final normalized = roundMoney(value);
  if (normalized <= 0) {
    return (
      amount: null,
      error: 'Payment must be at least PKR 0.01.',
    );
  }
  if (normalized >= total) {
    return (
      amount: null,
      error: 'Partial payment must be less than the purchase total.',
    );
  }
  return (amount: normalized, error: null);
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.amount,
    this.isTotal = false,
  });

  final String label;
  final double? amount;
  final bool isTotal;

  @override
  Widget build(BuildContext context) {
    final style = isTotal
        ? Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            )
        : Theme.of(context).textTheme.bodyLarge;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(
          amount == null ? 'PKR —' : 'PKR ${amount!.toStringAsFixed(2)}',
          style: style,
          key: ValueKey('${label.toLowerCase()}-amount'),
        ),
      ],
    );
  }
}
