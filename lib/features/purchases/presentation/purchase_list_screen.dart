import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/purchases/providers/purchase_providers.dart';

class PurchaseListScreen extends ConsumerStatefulWidget {
  const PurchaseListScreen({super.key});

  @override
  ConsumerState<PurchaseListScreen> createState() => _PurchaseListScreenState();
}

class _PurchaseListScreenState extends ConsumerState<PurchaseListScreen> {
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
    final history = ref.watch(purchaseHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Purchases')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SearchBar(
              key: const ValueKey('purchase-search'),
              controller: _searchController,
              leading: const Icon(Icons.search),
              hintText: 'Search supplier or notes...',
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
                    const Text('Could not load purchases.'),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => ref.invalidate(purchaseHistoryProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (purchases) => _buildPurchaseList(context, purchases),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('purchase-create'),
        onPressed: () => context.push('/purchases/create'),
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildPurchaseList(
    BuildContext context,
    List<PurchaseHistoryEntry> purchases,
  ) {
    if (purchases.isEmpty) {
      return const Center(child: Text('No purchases yet.'));
    }

    final query = _query.toLowerCase();
    final filtered = query.isEmpty
        ? purchases
        : purchases.where((entry) {
            final purchase = entry.purchase;
            return entry.supplier.name.toLowerCase().contains(query) ||
                (purchase.notes?.toLowerCase().contains(query) ?? false) ||
                purchase.id.toLowerCase().contains(query);
          }).toList(growable: false);

    if (filtered.isEmpty) {
      return const Center(child: Text('No purchases match your search.'));
    }

    final currency = CurrencyFormatter();
    final dateFormat = DateFormat.yMMMd().add_jm();

    return ListView.separated(
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final entry = filtered[index];
        final purchase = entry.purchase;
        final notes = purchase.notes?.trim();

        return ListTile(
          key: ValueKey('purchase-row-${purchase.id}'),
          leading: const CircleAvatar(
            child: Icon(Icons.shopping_bag_outlined),
          ),
          title: Text(entry.supplier.name),
          subtitle: Text(
            [
              dateFormat.format(purchase.createdAt),
              if (notes != null && notes.isNotEmpty) notes,
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                currency.format(purchase.total),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(_statusLabel(purchase)),
            ],
          ),
          onTap: () => context.push(
            '/transactions/${Uri.encodeComponent(purchase.id)}',
          ),
        );
      },
    );
  }

  String _statusLabel(Purchase purchase) {
    if (purchase.isVoided) return 'Voided';
    if (purchase.paymentStatus < 0 ||
        purchase.paymentStatus >= PaymentStatus.values.length) {
      return 'Unknown status';
    }

    return switch (PaymentStatus.values[purchase.paymentStatus]) {
      PaymentStatus.paid => 'Paid',
      PaymentStatus.partiallyPaid => 'Partially paid',
      PaymentStatus.pending => 'Pending',
      PaymentStatus.overdue => 'Overdue',
    };
  }
}
