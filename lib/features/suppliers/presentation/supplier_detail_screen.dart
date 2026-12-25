import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/supplier_payments/providers/supplier_payment_providers.dart';
import 'package:wm_app/features/suppliers/providers/supplier_providers.dart';

class SupplierDetailScreen extends ConsumerWidget {
  final String supplierId;

  const SupplierDetailScreen({super.key, required this.supplierId});

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete supplier?'),
        content: const Text(
          'A supplier with purchase or payment history cannot be deleted. '
          'Products linked to a supplier without history will be unlinked.',
        ),
        actions: [
          TextButton(
            onPressed: () => context.pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-supplier'),
            onPressed: () => context.pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(supplierServiceProvider).delete(supplierId);
      ref.invalidate(supplierAccountsProvider);
      ref.invalidate(productListProvider);
      ref.invalidate(productSuppliersProvider);
      ref.invalidate(supplierOverviewProvider(supplierId));
      ref.invalidate(supplierPaymentOptionsProvider);
      if (context.mounted) context.go('/suppliers');
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not delete the supplier. Please try again.';
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(supplierOverviewProvider(supplierId));
    final currency = CurrencyFormatter();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Supplier Details'),
        actions: [
          IconButton(
            key: const ValueKey('edit-supplier'),
            tooltip: 'Edit supplier',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/suppliers/$supplierId/edit'),
          ),
          IconButton(
            key: const ValueKey('delete-supplier'),
            tooltip: 'Delete supplier',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: overview.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load supplier.'),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(supplierOverviewProvider(supplierId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (details) {
            final supplier = details.account.supplier;
            final purchases = details.purchases;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              child: Icon(
                                Icons.local_shipping_outlined,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                supplier.name,
                                key: const ValueKey('supplier-detail-name'),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        if (supplier.phone != null) ...[
                          const SizedBox(height: 12),
                          _ContactLine(
                            icon: Icons.phone_outlined,
                            text: supplier.phone!,
                          ),
                        ],
                        if (supplier.email != null) ...[
                          const SizedBox(height: 8),
                          _ContactLine(
                            icon: Icons.email_outlined,
                            text: supplier.email!,
                          ),
                        ],
                        if (supplier.address != null) ...[
                          const SizedBox(height: 8),
                          _ContactLine(
                            icon: Icons.location_on_outlined,
                            text: supplier.address!,
                          ),
                        ],
                        if (supplier.notes != null) ...[
                          const SizedBox(height: 12),
                          Text(supplier.notes!),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        title: 'Outstanding Balance',
                        value: currency.format(details.account.balance),
                        color: details.account.balance > 0
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        title: 'Total Purchases',
                        value: currency.format(details.account.totalPurchases),
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const ValueKey('pay-supplier'),
                  onPressed: () => context.push('/suppliers/$supplierId/pay'),
                  icon: const Icon(Icons.payment),
                  label: const Text('Pay Supplier'),
                ),
                const SizedBox(height: 20),
                Text('Purchase History',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (purchases.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('No purchases yet.')),
                  )
                else
                  ...purchases.map((purchase) {
                    return Card(
                      child: ListTile(
                        key: ValueKey('purchase-row-${purchase.id}'),
                        title: Text(
                          'Purchase · ${DateFormat.yMMMd().format(purchase.createdAt)}',
                        ),
                        subtitle: purchase.isVoided
                            ? const Text('Voided')
                            : Text(
                                'Payment status: ${_paymentStatus(purchase.paymentStatus)}'),
                        trailing: Text(currency.format(purchase.total)),
                        onTap: () =>
                            context.push('/transactions/${purchase.id}'),
                      ),
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }

  String _paymentStatus(int index) {
    // Legacy/imported rows may contain an unknown enum value.
    if (index < 0 || index >= PaymentStatus.values.length) return 'Unknown';
    return switch (PaymentStatus.values[index]) {
      PaymentStatus.paid => 'Paid',
      PaymentStatus.partiallyPaid => 'Partially paid',
      PaymentStatus.pending => 'Pending',
      PaymentStatus.overdue => 'Overdue',
    };
  }
}

class _ContactLine extends StatelessWidget {
  const _ContactLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.color,
  });

  final String title;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
