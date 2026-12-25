import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';
import 'package:wm_app/features/receipts/providers/receipt_pdf_actions_provider.dart';
import 'package:wm_app/features/receipts/providers/receipt_providers.dart';

class ReceiptDetailScreen extends ConsumerWidget {
  const ReceiptDetailScreen({super.key, required this.receiptId});

  final String receiptId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receipt = ref.watch(receiptDataProvider(receiptId));
    final loadedReceipt = receipt.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Receipt Preview'),
        actions: [
          if (loadedReceipt != null) ...[
            IconButton(
              tooltip: 'Print / Save PDF',
              onPressed: () => _printReceipt(context, ref, loadedReceipt),
              icon: const Icon(Icons.print_outlined),
            ),
            Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'Share PDF',
                onPressed: () =>
                    _shareReceipt(buttonContext, ref, loadedReceipt),
                icon: const Icon(Icons.share_outlined),
              ),
            ),
          ],
        ],
      ),
      body: receipt.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load this receipt'),
              TextButton(
                onPressed: () => ref.invalidate(receiptDataProvider(receiptId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (data) => data == null
            ? const Center(child: Text('Receipt not found'))
            : _ReceiptContent(data: data),
      ),
    );
  }
}

Future<void> _printReceipt(
  BuildContext context,
  WidgetRef ref,
  ReceiptData data,
) async {
  try {
    await ref.read(receiptPdfActionsProvider).printReceipt(data);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not prepare or open the PDF. Try again.'),
      ),
    );
  }
}

Future<void> _shareReceipt(
  BuildContext context,
  WidgetRef ref,
  ReceiptData data,
) async {
  try {
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    await ref.read(receiptPdfActionsProvider).shareReceipt(
          data,
          sharePositionOrigin: origin,
        );
  } on ReceiptPdfShareUnavailableException {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'This browser cannot share PDFs. Use Print / Save PDF to save a copy.',
        ),
      ),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Could not prepare or share this PDF. Try Print / Save PDF instead.',
        ),
      ),
    );
  }
}

class _ReceiptContent extends StatelessWidget {
  const _ReceiptContent({required this.data});

  final ReceiptData data;

  @override
  Widget build(BuildContext context) {
    final currency = data.business?.currency ?? 'PKR';
    final settings = data.settings;
    final business = data.business;
    final showBusinessInfo = settings?.showBusinessInfo ?? true;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showBusinessInfo && business != null) ...[
                  Text(
                    business.name,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if (business.address?.isNotEmpty ?? false)
                    Text(business.address!, textAlign: TextAlign.center),
                  if (business.phone?.isNotEmpty ?? false)
                    Text('Phone: ${business.phone}',
                        textAlign: TextAlign.center),
                  if (business.email?.isNotEmpty ?? false)
                    Text(business.email!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                ],
                if (settings?.header?.isNotEmpty ?? false) ...[
                  Text(settings!.header!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                ],
                Text(
                  _receiptTypeLabel(data.type),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.2,
                      ),
                ),
                const Divider(height: 28),
                _ReceiptDetailRow(
                  label: 'Receipt number',
                  value: data.receipt.receiptNumber,
                ),
                _ReceiptDetailRow(
                  label: 'Date',
                  value: DateFormat('dd MMM yyyy, hh:mm a')
                      .format(data.receipt.createdAt),
                ),
                if (data.partyName?.isNotEmpty ?? false)
                  _ReceiptDetailRow(
                    label: data.partyLabel ?? 'Party',
                    value: data.partyName!,
                  ),
                if (data.partyPhone?.isNotEmpty ?? false)
                  _ReceiptDetailRow(label: 'Phone', value: data.partyPhone!),
                if (data.isVoided) ...[
                  const SizedBox(height: 12),
                  const Center(
                    child: Chip(
                      label: Text('VOIDED'),
                      avatar: Icon(Icons.block_outlined, size: 18),
                    ),
                  ),
                ],
                const Divider(height: 28),
                if (data.items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text('No item details on this receipt'),
                  )
                else ...[
                  for (final item in data.items)
                    _ReceiptItem(item: item, currency: currency),
                  const Divider(height: 24),
                ],
                _ReceiptDetailRow(
                  label: 'Subtotal',
                  value: _money(currency, data.subtotal),
                ),
                if (data.discount > 0)
                  _ReceiptDetailRow(
                    label: 'Discount',
                    value: _money(currency, data.discount),
                  ),
                const SizedBox(height: 6),
                _ReceiptDetailRow(
                  label: 'Total',
                  value: _money(currency, data.total),
                  emphasized: true,
                ),
                if (data.amountPaid != null)
                  _ReceiptDetailRow(
                    label: 'Amount paid',
                    value: _money(currency, data.amountPaid!),
                  ),
                if (data.balanceDue != null && data.balanceDue! > 0)
                  _ReceiptDetailRow(
                    label: 'Balance due',
                    value: _money(currency, data.balanceDue!),
                  ),
                _ReceiptDetailRow(
                  label: 'Payment method',
                  value: data.amountPaid != null && data.amountPaid! <= 0
                      ? 'No payment yet'
                      : data.paymentMethod.label,
                ),
                if (data.notes?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 12),
                  Text('Notes', style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 4),
                  Text(data.notes!),
                ],
                if (settings?.footer?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 20),
                  Text(settings!.footer!, textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReceiptItem extends StatelessWidget {
  const _ReceiptItem({required this.item, required this.currency});

  final LineItemView item;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final variant = item.variant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.productName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 12),
              Text(_money(currency, item.total)),
            ],
          ),
          if (variant != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                productVariantLabel(variant),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          const SizedBox(height: 2),
          Text(
            '${_quantity(item.quantity)} × ${_money(currency, item.unitPrice)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ReceiptDetailRow extends StatelessWidget {
  const _ReceiptDetailRow({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final style = emphasized
        ? Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            )
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

String _money(String currency, double value) =>
    '$currency ${NumberFormat('#,##0.00').format(value)}';

String _quantity(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';

String _receiptTypeLabel(ReceiptType type) => switch (type) {
      ReceiptType.sale => 'SALE RECEIPT',
      ReceiptType.purchase => 'PURCHASE RECEIPT',
      ReceiptType.supplierPayment => 'SUPPLIER PAYMENT RECEIPT',
      ReceiptType.customerPayment => 'CUSTOMER PAYMENT RECEIPT',
    };
