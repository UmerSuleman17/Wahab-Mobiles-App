import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/widgets/bank_account_selector.dart';
import 'package:wm_app/core/widgets/payment_method_selector.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/scanner/providers/scanner_providers.dart';
import 'package:wm_app/features/sales/presentation/sale_line_items_editor.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class CreateSaleScreen extends ConsumerStatefulWidget {
  const CreateSaleScreen({super.key});

  @override
  ConsumerState<CreateSaleScreen> createState() => _CreateSaleScreenState();
}

class _CreateSaleScreenState extends ConsumerState<CreateSaleScreen> {
  final _discountController = TextEditingController(text: '0');
  final _notesController = TextEditingController();
  List<SaleLineEntry> _lines = const [];
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String? _bankAccountId;
  String? _formError;
  bool _isSubmitting = false;
  ProductLookupResult? _scannedSelection;
  int _scanSelectionRevision = 0;

  double get _subtotal => roundMoney(
        _lines.fold<double>(0, (sum, line) => sum + line.total),
      );

  Future<void> _scanProduct() async {
    if (_isSubmitting) return;
    final selection =
        await context.push<ProductLookupResult>('/scanner?forSale=1');
    if (!mounted || selection == null) return;
    setState(() {
      _scannedSelection = selection;
      _scanSelectionRevision++;
      _formError = null;
    });
  }

  @override
  void dispose() {
    _discountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (_lines.isEmpty) {
      setState(() => _formError = 'Add at least one sale item.');
      return;
    }

    final discount = _parseDiscount(_discountController.text, _subtotal);
    if (discount.error != null) {
      setState(() => _formError = discount.error);
      return;
    }
    if (_paymentMethod == PaymentMethod.bank && _bankAccountId == null) {
      setState(
          () => _formError = 'Select a saved bank account for the transfer.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      await ref.read(saleServiceProvider).createCashSale(
            _lines.map((line) => line.input).toList(growable: false),
            _paymentMethod,
            discount: discount.amount!,
            bankAccountId: _bankAccountId,
            notes: _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim(),
          );

      ref.invalidate(productListProvider);
      ref.invalidate(transactionHistoryProvider);
      for (final productId
          in _lines.map((line) => line.input.productId).toSet()) {
        ref.invalidate(productByIdProvider(productId));
        ref.invalidate(productVariantsProvider(productId));
        ref.invalidate(productStockHistoryProvider(productId));
      }
      if (mounted) {
        if (GoRouter.maybeOf(context) == null) {
          Navigator.of(context).pop();
        } else {
          context.pop();
        }
      }
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not save the sale. Please try again.';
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
    final discount = _parseDiscount(_discountController.text, _subtotal);
    final total = discount.error == null
        ? roundMoney(_subtotal - discount.amount!)
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('New Sale')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SaleLineItemsEditor(
                        lines: _lines,
                        initialProductId: _scannedSelection?.product.id,
                        initialVariantId: _scannedSelection?.variant?.id,
                        selectionRevision: _scanSelectionRevision,
                        onScanProduct: _isSubmitting ? null : _scanProduct,
                        onChanged: (lines) => setState(() {
                          _lines = lines;
                          _formError = null;
                        }),
                      ),
                      const Divider(height: 32),
                      TextField(
                        key: const ValueKey('sale-discount'),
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
                      PaymentMethodSelector(
                        fieldKey: const ValueKey('sale-payment-method'),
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
                      if (_paymentMethod == PaymentMethod.bank) ...[
                        const SizedBox(height: 12),
                        BankAccountSelector(
                          value: _bankAccountId,
                          onChanged: (id) =>
                              setState(() => _bankAccountId = id),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('sale-notes'),
                        controller: _notesController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Notes (optional)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _SummaryRow(
                        label: 'Subtotal',
                        amount: _subtotal,
                      ),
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
                          key: const ValueKey('sale-form-error'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('confirm-sale'),
                  onPressed: _isSubmitting ? null : _submit,
                  child: Text(_isSubmitting ? 'Saving…' : 'Confirm Sale'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

({double? amount, String? error}) _parseDiscount(
    String input, double subtotal) {
  final value = input.trim().isEmpty ? 0.0 : double.tryParse(input.trim());
  if (value == null || !value.isFinite || value < 0) {
    return (
      amount: null,
      error: 'Enter a valid discount amount of zero or more.'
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
