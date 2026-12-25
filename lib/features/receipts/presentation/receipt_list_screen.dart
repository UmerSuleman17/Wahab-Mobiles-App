import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/features/receipts/providers/receipt_providers.dart';

class ReceiptListScreen extends ConsumerStatefulWidget {
  const ReceiptListScreen({super.key});

  @override
  ConsumerState<ReceiptListScreen> createState() => _ReceiptListScreenState();
}

class _ReceiptListScreenState extends ConsumerState<ReceiptListScreen> {
  late final TextEditingController _searchController;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(receiptHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Receipts')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SearchBar(
              key: const ValueKey('receipt-search'),
              controller: _searchController,
              leading: const Icon(Icons.search),
              hintText: 'Search receipt number...',
              onChanged: (value) => setState(() => _query = value.trim()),
            ),
          ),
          Expanded(
            child: history.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load receipts.'),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => ref.invalidate(receiptHistoryProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (receipts) => _buildReceiptList(context, receipts),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReceiptList(BuildContext context, List<Receipt> receipts) {
    if (receipts.isEmpty) {
      return const Center(child: Text('No receipts yet.'));
    }

    final query = _query.toLowerCase();
    final filtered = query.isEmpty
        ? receipts
        : receipts
            .where((receipt) =>
                receipt.receiptNumber.toLowerCase().contains(query))
            .toList(growable: false);

    if (filtered.isEmpty) {
      return const Center(child: Text('No receipts match your search.'));
    }

    final currency = CurrencyFormatter();
    final dateFormat = DateFormat.yMMMd().add_jm();

    return ListView.separated(
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final receipt = filtered[index];
        return ListTile(
          key: ValueKey('receipt-row-${receipt.id}'),
          leading: const CircleAvatar(
            child: Icon(Icons.receipt_long_outlined),
          ),
          title: Text(receipt.receiptNumber),
          subtitle: Text(dateFormat.format(receipt.createdAt)),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                currency.format(receipt.total),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(_receiptTypeLabel(receipt.type)),
            ],
          ),
          onTap: () => context.push('/receipts/${receipt.id}'),
        );
      },
    );
  }

  String _receiptTypeLabel(int typeIndex) {
    if (typeIndex < 0 || typeIndex >= ReceiptType.values.length) {
      return 'Receipt';
    }

    return switch (ReceiptType.values[typeIndex]) {
      ReceiptType.sale => 'Sale',
      ReceiptType.purchase => 'Purchase',
      ReceiptType.supplierPayment => 'Supplier payment',
      ReceiptType.customerPayment => 'Customer payment',
    };
  }
}
