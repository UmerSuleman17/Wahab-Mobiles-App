import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/features/customers/providers/customer_providers.dart';

class CustomerListScreen extends ConsumerStatefulWidget {
  const CustomerListScreen({super.key});

  @override
  ConsumerState<CustomerListScreen> createState() => _CustomerListScreenState();
}

class _CustomerListScreenState extends ConsumerState<CustomerListScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customerAccountsProvider);
    final query = _searchController.text.trim().toLowerCase();
    final currency = CurrencyFormatter(
      symbol: ref.watch(customerCurrencyProvider).valueOrNull ?? 'PKR',
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Customers')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SearchBar(
                key: const ValueKey('customer-search'),
                controller: _searchController,
                leading: const Icon(Icons.search),
                hintText: 'Search customers',
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: customers.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not load customers.'),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(customerAccountsProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                data: (rows) {
                  final filtered = rows.where((account) {
                    final customer = account.customer;
                    return query.isEmpty ||
                        customer.name.toLowerCase().contains(query) ||
                        (customer.phone ?? '').toLowerCase().contains(query);
                  }).toList(growable: false);

                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        rows.isEmpty
                            ? 'No customers yet. Add a customer to get started.'
                            : 'No customers match your search.',
                        textAlign: TextAlign.center,
                      ),
                    );
                  }

                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final account = filtered[index];
                      final customer = account.customer;
                      final balance = currency.format(account.outstanding);
                      final balanceColor = account.outstanding > 0.009
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant;

                      return ListTile(
                        key: ValueKey('customer-row-${customer.id}'),
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(customer.name),
                        subtitle: Text(
                          [
                            customer.phone ?? 'No phone number',
                            if (account.hasOverdue) 'Overdue',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(
                          balance,
                          style: TextStyle(
                            color: balanceColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onTap: () => context.push('/customers/${customer.id}'),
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
        key: const ValueKey('add-customer'),
        tooltip: 'Add customer',
        onPressed: () => context.push('/customers/add'),
        child: const Icon(Icons.add),
      ),
    );
  }
}
