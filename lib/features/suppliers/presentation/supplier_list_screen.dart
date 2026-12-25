import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/features/suppliers/providers/supplier_providers.dart';

class SupplierListScreen extends ConsumerStatefulWidget {
  const SupplierListScreen({super.key});

  @override
  ConsumerState<SupplierListScreen> createState() => _SupplierListScreenState();
}

class _SupplierListScreenState extends ConsumerState<SupplierListScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(supplierAccountsProvider);
    final query = _searchController.text.trim().toLowerCase();
    final currency = CurrencyFormatter();

    return Scaffold(
      appBar: AppBar(title: const Text('Suppliers')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SearchBar(
                key: const ValueKey('supplier-search'),
                controller: _searchController,
                leading: const Icon(Icons.search),
                hintText: 'Search suppliers',
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: accounts.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not load suppliers.'),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(supplierAccountsProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                data: (rows) {
                  final filtered = rows.where((account) {
                    final supplier = account.supplier;
                    return query.isEmpty ||
                        supplier.name.toLowerCase().contains(query) ||
                        (supplier.phone ?? '').toLowerCase().contains(query) ||
                        (supplier.email ?? '').toLowerCase().contains(query);
                  }).toList(growable: false);

                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        rows.isEmpty
                            ? 'No suppliers yet. Add a supplier to get started.'
                            : 'No suppliers match your search.',
                        textAlign: TextAlign.center,
                      ),
                    );
                  }

                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final account = filtered[index];
                      final supplier = account.supplier;
                      final contact = [supplier.phone, supplier.email]
                          .where((value) => value != null && value.isNotEmpty)
                          .join(' · ');
                      final balanceColor = account.balance > 0
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant;

                      return ListTile(
                        key: ValueKey('supplier-row-${supplier.id}'),
                        leading: const CircleAvatar(
                          child: Icon(Icons.local_shipping_outlined),
                        ),
                        title: Text(supplier.name),
                        subtitle: Text(
                          contact.isEmpty ? 'No contact details' : contact,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              currency.format(account.balance),
                              style: TextStyle(
                                color: balanceColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${account.purchaseCount} purchases',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                        onTap: () => context.push('/suppliers/${supplier.id}'),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        key: const ValueKey('add-supplier'),
        tooltip: 'Add supplier',
        onPressed: () => context.push('/suppliers/add'),
        child: const Icon(Icons.add),
      ),
    );
  }
}
