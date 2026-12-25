import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/bank_account_providers.dart';

class BankAccountSelector extends ConsumerWidget {
  const BankAccountSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.required = true,
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final bool required;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(bankAccountsProvider);
    return accounts.when(
      loading: () => const InputDecorator(
        decoration: InputDecoration(
          labelText: 'Bank account',
          border: OutlineInputBorder(),
        ),
        child: LinearProgressIndicator(),
      ),
      error: (_, __) => const InputDecorator(
        decoration: InputDecoration(
          labelText: 'Bank account',
          border: OutlineInputBorder(),
          errorText: 'Could not load saved accounts. Retry in settings.',
        ),
        child: Text('Account list unavailable'),
      ),
      data: (items) {
        final selected = items.where((account) => account.id == value);
        final account = selected.isEmpty ? null : selected.first;
        final usable = items.where((item) => !item.requiresReentry).toList();
        final hasUsableAccounts = usable.isNotEmpty;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: const ValueKey('bank-account-picker'),
              borderRadius: BorderRadius.circular(12),
              onTap: hasUsableAccounts ? () => _choose(context, items) : null,
              child: InputDecorator(
                isEmpty: account == null,
                decoration: InputDecoration(
                  labelText: 'Bank account',
                  border: const OutlineInputBorder(),
                  errorText: required && account == null
                      ? 'Select a saved bank account.'
                      : null,
                  suffixIcon: const Icon(Icons.search),
                ),
                child: Text(
                  account == null
                      ? (hasUsableAccounts
                          ? 'Choose a saved account'
                          : 'No ready account available')
                      : '${account.nickname ?? account.bankName} · ${account.maskedIdentifier}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (account != null)
              Padding(
                padding: const EdgeInsets.only(left: 12, top: 4),
                child: Text(
                  '${account.bankName} · ${account.accountHolder}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (items.any((item) => item.requiresReentry))
              const Padding(
                padding: EdgeInsets.only(left: 12, top: 4),
                child: Text(
                  'Some accounts need their identifier entered again before use.',
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _manage(context, ref),
                icon: const Icon(Icons.manage_accounts_outlined),
                label: const Text('Add or re-enter account'),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _choose(
    BuildContext context,
    List<BankAccount> accounts,
  ) async {
    final selectedId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _BankAccountSearchSheet(accounts: accounts),
    );
    if (selectedId != null) onChanged(selectedId);
  }

  Future<void> _manage(BuildContext context, WidgetRef ref) async {
    await context.push('/settings/bank-accounts');
    ref.invalidate(bankAccountsProvider);
  }
}

class _BankAccountSearchSheet extends StatefulWidget {
  const _BankAccountSearchSheet({required this.accounts});

  final List<BankAccount> accounts;

  @override
  State<_BankAccountSearchSheet> createState() =>
      _BankAccountSearchSheetState();
}

class _BankAccountSearchSheetState extends State<_BankAccountSearchSheet> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final filtered = widget.accounts.where((account) {
      final searchText = [
        account.nickname,
        account.bankName,
        account.accountHolder,
        account.maskedIdentifier,
        account.branch,
      ].whereType<String>().join(' ').toLowerCase();
      return searchText.contains(query);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.65,
          child: Column(
            children: [
              Text('Choose bank account',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Search accounts',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('No matching accounts'))
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final account = filtered[index];
                          return ListTile(
                            key: ValueKey('bank-account-${account.id}'),
                            leading: const Icon(Icons.account_balance),
                            title: Text(
                              account.nickname?.isNotEmpty == true
                                  ? account.nickname!
                                  : account.bankName,
                            ),
                            subtitle: Text(
                              '${account.bankName} · ${account.accountHolder}\n'
                              '${account.maskedIdentifier}',
                            ),
                            isThreeLine: true,
                            trailing: account.requiresReentry
                                ? const Text('Re-enter')
                                : null,
                            onTap: account.requiresReentry
                                ? null
                                : () => Navigator.of(context).pop(account.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
