import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/core/widgets/bank_account_selector.dart';
import 'package:wm_app/core/widgets/payment_method_selector.dart';
import 'package:wm_app/features/customers/providers/customer_providers.dart';
import 'package:wm_app/features/dashboard/providers/dashboard_providers.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/scanner/providers/scanner_providers.dart';
import 'package:wm_app/features/sales/presentation/sale_line_items_editor.dart';
import 'package:wm_app/features/sales/providers/sale_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';
import 'package:wm_app/features/receipts/providers/receipt_providers.dart';

class CreateCreditSaleScreen extends ConsumerStatefulWidget {
  const CreateCreditSaleScreen({super.key});

  @override
  ConsumerState<CreateCreditSaleScreen> createState() =>
      _CreateCreditSaleScreenState();
}

class _CreateCreditSaleScreenState
    extends ConsumerState<CreateCreditSaleScreen> {
  final _discountController = TextEditingController(text: '0');
  final _receivedController = TextEditingController(text: '0');
  final _notesController = TextEditingController();
  List<SaleLineEntry> _lines = const [];
  String? _customerId;
  DateTime? _dueDate;
  PaymentMethod _paymentMethod = PaymentMethod.cash;
  String? _bankAccountId;
  String? _formError;
  bool _isSubmitting = false;
  ProductLookupResult? _scannedSelection;
  int _scanSelectionRevision = 0;

  double get _subtotal =>
      roundMoney(_lines.fold<double>(0, (sum, line) => sum + line.total));

  @override
  void dispose() {
    _discountController.dispose();
    _receivedController.dispose();
    _notesController.dispose();
    super.dispose();
  }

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

  Future<void> _addCustomer() async {
    await context.push('/customers/add');
    if (!mounted) return;
    ref.invalidate(customerAccountsProvider);
  }

  Future<void> _chooseDueDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 20),
    );
    if (!mounted || date == null) return;
    setState(() {
      _dueDate = date;
      _formError = null;
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (_lines.isEmpty) {
      setState(() => _formError = 'Add at least one sale item.');
      return;
    }
    if (_customerId == null) {
      setState(() => _formError = 'Select a customer.');
      return;
    }

    final discount = _parseDiscount(_discountController.text, _subtotal);
    if (discount.error != null) {
      setState(() => _formError = discount.error);
      return;
    }
    final total = roundMoney(_subtotal - discount.amount!);
    final received = _parseReceived(_receivedController.text, total);
    if (received.error != null) {
      setState(() => _formError = received.error);
      return;
    }
    final amountReceived = received.amount!;
    final outstanding = roundMoney(total - amountReceived);
    if (outstanding > 0.009 && _dueDate == null) {
      setState(
          () => _formError = 'Select a due date for the outstanding balance.');
      return;
    }
    if (outstanding > 0.009 && _dueDate != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final dueDay = DateTime(_dueDate!.year, _dueDate!.month, _dueDate!.day);
      if (dueDay.isBefore(today)) {
        setState(() => _formError = 'Due date cannot be in the past.');
        return;
      }
    }
    if (_paymentMethod == PaymentMethod.bank &&
        amountReceived > 0 &&
        _bankAccountId == null) {
      setState(
        () => _formError = 'Select a saved bank account for the transfer.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      await ref.read(saleServiceProvider).createCreditSale(
            _lines.map((line) => line.input).toList(growable: false),
            _customerId!,
            amountReceived,
            _dueDate,
            method: _paymentMethod,
            discount: discount.amount!,
            notes: _notesController.text.trim().isEmpty
                ? null
                : _notesController.text.trim(),
            bankAccountId: amountReceived > 0 ? _bankAccountId : null,
          );

      ref.invalidate(productListProvider);
      ref.invalidate(customerAccountsProvider);
      ref.invalidate(customerOverviewProvider(_customerId!));
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(saleHistoryProvider);
      ref.invalidate(transactionHistoryProvider);
      ref.invalidate(receiptHistoryProvider);
      for (final productId
          in _lines.map((line) => line.input.productId).toSet()) {
        ref.invalidate(productByIdProvider(productId));
        ref.invalidate(productVariantsProvider(productId));
        ref.invalidate(productStockHistoryProvider(productId));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Credit sale saved.')),
        );
        if (GoRouter.maybeOf(context) == null) {
          Navigator.of(context).pop();
        } else {
          context.pop();
        }
      }
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not save the credit sale. Please try again.';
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
    final totalResult = _parseDiscount(_discountController.text, _subtotal);
    final total = totalResult.error == null
        ? roundMoney(_subtotal - totalResult.amount!)
        : null;
    final receivedResult =
        total == null ? null : _parseReceived(_receivedController.text, total);
    final received = receivedResult?.amount;
    final outstanding =
        received == null || total == null ? null : roundMoney(total - received);
    final currency = CurrencyFormatter(
      symbol: ref.watch(customerCurrencyProvider).valueOrNull ?? 'PKR',
    );

    return Scaffold(
      appBar: AppBar(title: const Text('New Credit Sale')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CustomerSelector(
                      selectedId: _customerId,
                      onChanged: (id) => setState(() {
                        _customerId = id;
                        _formError = null;
                      }),
                      onAddCustomer: _isSubmitting ? null : _addCustomer,
                    ),
                    const SizedBox(height: 16),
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
                      key: const ValueKey('credit-discount'),
                      controller: _discountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Discount (${currency.symbol})',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() => _formError = null),
                    ),
                    const SizedBox(height: 12),
                    PaymentMethodSelector(
                      fieldKey: const ValueKey('credit-payment-method'),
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
                        (received ?? 0) > 0) ...[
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
                      key: const ValueKey('credit-amount-received'),
                      controller: _receivedController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Amount received (${currency.symbol})',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() => _formError = null),
                    ),
                    const SizedBox(height: 12),
                    if (total != null) ...[
                      _SummaryRow(
                        label: 'Subtotal',
                        amount: _subtotal,
                        currency: currency,
                      ),
                      const SizedBox(height: 4),
                      _SummaryRow(
                        label: 'Discount',
                        amount: totalResult.amount,
                        currency: currency,
                      ),
                      const Divider(height: 20),
                      _SummaryRow(
                        label: 'Sale total',
                        amount: total,
                        currency: currency,
                        isTotal: true,
                      ),
                      _SummaryRow(
                        label: 'Balance due',
                        amount: outstanding,
                        currency: currency,
                        isTotal: true,
                      ),
                    ],
                    if (outstanding != null && outstanding > 0.009) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('credit-due-date'),
                        onPressed: _isSubmitting ? null : _chooseDueDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(
                          _dueDate == null
                              ? 'Select due date *'
                              : 'Due ${MaterialLocalizations.of(context).formatMediumDate(_dueDate!)}',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('credit-notes'),
                      controller: _notesController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.info_outline),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'WhatsApp reminders are prepared manually '
                                'from the customer profile. Messages are never '
                                'sent automatically.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_formError case final message?) ...[
                      const SizedBox(height: 8),
                      Text(
                        message,
                        key: const ValueKey('credit-form-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('confirm-credit-sale'),
                  onPressed: _isSubmitting ? null : _submit,
                  child: Text(
                    _isSubmitting ? 'Saving…' : 'Confirm Credit Sale',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerSelector extends ConsumerWidget {
  const _CustomerSelector({
    required this.selectedId,
    required this.onChanged,
    required this.onAddCustomer,
  });

  final String? selectedId;
  final ValueChanged<String?> onChanged;
  final VoidCallback? onAddCustomer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(customerAccountsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        accounts.when(
          loading: () => const InputDecorator(
            decoration: InputDecoration(labelText: 'Customer *'),
            child: LinearProgressIndicator(),
          ),
          error: (error, stackTrace) => Row(
            children: [
              const Expanded(child: Text('Could not load customers.')),
              TextButton(
                onPressed: () => ref.invalidate(customerAccountsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
          data: (rows) => rows.isEmpty
              ? const InputDecorator(
                  decoration: InputDecoration(labelText: 'Customer *'),
                  child: Text('Add a customer before recording a credit sale.'),
                )
              : DropdownButtonFormField<String>(
                  key: const ValueKey('credit-customer-selector'),
                  value: rows.any((row) => row.customer.id == selectedId)
                      ? selectedId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Customer *',
                    border: OutlineInputBorder(),
                  ),
                  items: rows
                      .map((row) => DropdownMenuItem(
                            value: row.customer.id,
                            child: Text(
                              row.customer.phone?.isNotEmpty == true
                                  ? '${row.customer.name} · ${row.customer.phone}'
                                  : row.customer.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(growable: false),
                  onChanged: onChanged,
                ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onAddCustomer,
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Add customer'),
          ),
        ),
      ],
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
      error: 'Enter a valid discount amount of zero or more.'
    );
  }
  final normalized = roundMoney(value);
  if (value > 0 && normalized == 0) {
    return (amount: null, error: 'Discount must be at least 0.01.');
  }
  if (normalized >= subtotal) {
    return (amount: null, error: 'Discount must be less than subtotal.');
  }
  return (amount: normalized, error: null);
}

({double? amount, String? error}) _parseReceived(String input, double total) {
  final value = input.trim().isEmpty ? 0.0 : double.tryParse(input.trim());
  if (value == null || !value.isFinite || value < 0) {
    return (
      amount: null,
      error: 'Enter a valid amount received of zero or more.'
    );
  }
  final normalized = roundMoney(value);
  if (value > 0 && normalized == 0) {
    return (amount: null, error: 'Amount received must be at least 0.01.');
  }
  if (normalized > total) {
    return (
      amount: null,
      error: 'Received amount cannot exceed the sale total.'
    );
  }
  return (amount: normalized, error: null);
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.amount,
    required this.currency,
    this.isTotal = false,
  });

  final String label;
  final double? amount;
  final CurrencyFormatter currency;
  final bool isTotal;

  @override
  Widget build(BuildContext context) {
    final style = isTotal
        ? Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            )
        : Theme.of(context).textTheme.bodyLarge;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: style),
        Text(
          amount == null ? '${currency.symbol} —' : currency.format(amount!),
          style: style,
          key: ValueKey('${label.toLowerCase().replaceAll(' ', '-')}-amount'),
        ),
      ],
    );
  }
}
