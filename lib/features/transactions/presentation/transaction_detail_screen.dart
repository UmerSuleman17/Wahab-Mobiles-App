import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/dashboard/providers/dashboard_providers.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';
import 'package:wm_app/features/receipts/providers/receipt_providers.dart';
import 'package:wm_app/features/reports/providers/report_providers.dart';
import 'package:wm_app/features/supplier_payments/providers/supplier_payment_providers.dart';
import 'package:wm_app/features/suppliers/providers/supplier_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class TransactionDetailScreen extends ConsumerWidget {
  final String transactionId;
  const TransactionDetailScreen({super.key, required this.transactionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final record = ref.watch(transactionRecordProvider(transactionId));
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction details')),
      body: record.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load transaction details'),
              TextButton(
                onPressed: () =>
                    ref.invalidate(transactionRecordProvider(transactionId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (value) => value == null
            ? const Center(child: Text('Transaction not found'))
            : _TransactionDetails(record: value),
      ),
    );
  }
}

class _TransactionDetails extends ConsumerStatefulWidget {
  const _TransactionDetails({required this.record});

  final TransactionRecord record;

  @override
  ConsumerState<_TransactionDetails> createState() =>
      _TransactionDetailsState();
}

class _TransactionDetailsState extends ConsumerState<_TransactionDetails> {
  bool _isVoiding = false;

  Future<void> _confirmVoidPayment() async {
    final isSupplierPayment =
        widget.record.type == TransactionType.supplierPayment;
    final title =
        isSupplierPayment ? 'Void supplier payment?' : 'Void customer payment?';
    final effectDescription =
        isSupplierPayment ? 'The supplier balance' : 'The linked sale balance';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(
          'The payment and receipt will remain in history. '
          '$effectDescription and any cash entry will be reversed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Void payment'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isVoiding = true);
    try {
      if (isSupplierPayment) {
        await ref
            .read(supplierPaymentServiceProvider)
            .voidPayment(widget.record.id);
      } else {
        await ref
            .read(customerPaymentServiceProvider)
            .voidPayment(widget.record.id);
      }
      if (!mounted) return;
      ref.invalidate(transactionRecordProvider(widget.record.id));
      ref.invalidate(transactionHistoryProvider);
      ref.invalidate(receiptDataProvider);
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(reportDetailProvider);
      if (isSupplierPayment) {
        ref.invalidate(supplierPaymentOptionsProvider);
        final supplierId = widget.record.supplierId;
        if (supplierId != null) {
          ref.invalidate(supplierOverviewProvider(supplierId));
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isSupplierPayment
                ? 'Supplier payment voided'
                : 'Customer payment voided',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not void this payment. Refresh and try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isVoiding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final lineItems = switch (record.type) {
      TransactionType.sale => ref.watch(saleLineItemsProvider(record.id)),
      TransactionType.purchase =>
        ref.watch(purchaseLineItemsProvider(record.id)),
      _ => null,
    };
    final details = <(String, String)>[
      ('Transaction ID', record.id),
      ('Type', _label(record.type.name)),
      ('Date', DateFormat('dd MMM yyyy, hh:mm a').format(record.date)),
      if (record.paymentMethod != null)
        ('Payment method', record.paymentMethod!.label),
      if (record.status != null) ('Status', _label(record.status!.name)),
      if (record.isVoided) ('Record state', 'Voided'),
      if (record.subtitle?.isNotEmpty ?? false) ('Note', record.subtitle!),
    ];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(Icons.receipt_long_outlined, size: 40),
                const SizedBox(height: 12),
                Text(
                  record.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  NumberFormat('#,##0.00').format(record.amount),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              for (var index = 0; index < details.length; index++) ...[
                _DetailRow(label: details[index].$1, value: details[index].$2),
                if (index != details.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
        if (lineItems != null) ...[
          const SizedBox(height: 16),
          _LineItemsCard(
            lineItems: lineItems,
            onRetry: () {
              if (record.type == TransactionType.sale) {
                ref.invalidate(saleLineItemsProvider(record.id));
              } else {
                ref.invalidate(purchaseLineItemsProvider(record.id));
              }
            },
          ),
        ],
        if ((record.type == TransactionType.customerPayment ||
                record.type == TransactionType.supplierPayment) &&
            !record.isVoided) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _isVoiding ? null : _confirmVoidPayment,
            icon: _isVoiding
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.undo),
            label: Text(
              _isVoiding
                  ? 'Voiding payment…'
                  : record.type == TransactionType.supplierPayment
                      ? 'Void supplier payment'
                      : 'Void customer payment',
            ),
          ),
        ],
      ],
    );
  }
}

class _LineItemsCard extends StatelessWidget {
  const _LineItemsCard({required this.lineItems, required this.onRetry});

  final AsyncValue<List<LineItemView>> lineItems;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Line items', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            lineItems.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) => Row(
                children: [
                  const Expanded(child: Text('Could not load line items.')),
                  TextButton(onPressed: onRetry, child: const Text('Retry')),
                ],
              ),
              data: (items) => items.isEmpty
                  ? const Text('No line items recorded')
                  : Column(
                      children: [
                        for (var index = 0; index < items.length; index++) ...[
                          if (index > 0) const Divider(height: 20),
                          _LineItemRow(item: items[index]),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineItemRow extends StatelessWidget {
  const _LineItemRow({required this.item});

  final LineItemView item;

  @override
  Widget build(BuildContext context) {
    final money = NumberFormat('#,##0.00');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.productName,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 2),
              Text(
                item.variant == null
                    ? 'Variant unavailable'
                    : productVariantLabel(item.variant!),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              Text(
                '${NumberFormat('#,##0.##').format(item.quantity)} × '
                '${money.format(item.unitPrice)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          money.format(item.total),
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

String _label(String value) =>
    value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';
