import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/sales/providers/sale_providers.dart';

class SaleListScreen extends ConsumerStatefulWidget {
  const SaleListScreen({super.key});

  @override
  ConsumerState<SaleListScreen> createState() => _SaleListScreenState();
}

class _SaleListScreenState extends ConsumerState<SaleListScreen> {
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
    final history = ref.watch(saleHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Sales')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SearchBar(
              key: const ValueKey('sale-search'),
              controller: _searchController,
              leading: const Icon(Icons.search),
              hintText: 'Search customer, notes, or sale ID...',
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
                    const Text('Could not load sales.'),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => ref.invalidate(saleHistoryProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (sales) => _buildSaleList(context, sales),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('sale-create'),
        onPressed: _showCreateChoices,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildSaleList(BuildContext context, List<SaleHistoryEntry> sales) {
    if (sales.isEmpty) return const Center(child: Text('No sales yet.'));

    final query = _query.toLowerCase();
    final filtered = query.isEmpty
        ? sales
        : sales.where((entry) {
            final sale = entry.sale;
            return (entry.customer?.name.toLowerCase().contains(query) ??
                    false) ||
                (sale.notes?.toLowerCase().contains(query) ?? false) ||
                sale.id.toLowerCase().contains(query);
          }).toList(growable: false);

    if (filtered.isEmpty) {
      return const Center(child: Text('No sales match your search.'));
    }

    final currency = CurrencyFormatter();
    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final entry = filtered[index];
        final sale = entry.sale;
        final typeLabel = _saleTypeLabel(sale.saleType);
        final statusLabel = _statusLabel(sale);
        final details = [
          DateFormat('MMM d, y').format(sale.createdAt),
          if (entry.customer != null) typeLabel,
          if (sale.notes != null && sale.notes!.isNotEmpty) sale.notes!,
        ];

        return ListTile(
          key: ValueKey('sale-row-${sale.id}'),
          leading: CircleAvatar(
            backgroundColor: sale.isVoided
                ? Colors.grey.shade200
                : sale.saleType == SaleType.credit.index
                    ? Colors.orange.shade100
                    : Colors.green.shade100,
            child: Icon(
              sale.isVoided
                  ? Icons.block
                  : sale.saleType == SaleType.credit.index
                      ? Icons.schedule
                      : Icons.point_of_sale,
              color: sale.isVoided
                  ? Colors.grey
                  : sale.saleType == SaleType.credit.index
                      ? Colors.orange
                      : Colors.green,
            ),
          ),
          title: Text(entry.customer?.name ?? typeLabel),
          subtitle: Text(details.join(' · ')),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                currency.format(sale.total),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(statusLabel),
            ],
          ),
          onTap: () => context.push(
            '/transactions/${Uri.encodeComponent(sale.id)}',
          ),
        );
      },
    );
  }

  String _saleTypeLabel(int value) {
    if (value < 0 || value >= SaleType.values.length) return 'Sale';
    return switch (SaleType.values[value]) {
      SaleType.cash => 'Cash sale',
      SaleType.credit => 'Credit sale',
      SaleType.partial => 'Partial sale',
    };
  }

  String _statusLabel(Sale sale) {
    if (sale.isVoided) return 'Voided';
    return switch (effectiveSaleStatus(sale)) {
      PaymentStatus.paid => 'Paid',
      PaymentStatus.partiallyPaid => 'Partially paid',
      PaymentStatus.pending => 'Pending',
      PaymentStatus.overdue => 'Overdue',
    };
  }

  void _showCreateChoices() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.point_of_sale),
            title: const Text('Cash Sale'),
            onTap: () {
              Navigator.pop(context);
              this.context.push('/sales/create');
            },
          ),
          ListTile(
            leading: const Icon(Icons.credit_card),
            title: const Text('Credit Sale'),
            onTap: () {
              Navigator.pop(context);
              this.context.push('/sales/create-credit');
            },
          ),
        ],
      ),
    );
  }
}
