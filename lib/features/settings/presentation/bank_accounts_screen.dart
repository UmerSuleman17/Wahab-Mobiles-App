import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/bank_account_providers.dart';
import 'package:wm_app/services/bank_account_service.dart';

class BankAccountsScreen extends ConsumerWidget {
  const BankAccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(bankAccountsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Bank Accounts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add account'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          const _StorageNotice(),
          const SizedBox(height: 12),
          accounts.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline),
                title: const Text('Could not load bank accounts'),
                subtitle: Text('$error'),
                trailing: IconButton(
                  tooltip: 'Retry',
                  onPressed: () => ref.invalidate(bankAccountsProvider),
                  icon: const Icon(Icons.refresh),
                ),
              ),
            ),
            data: (items) => items.isEmpty
                ? const _EmptyAccounts()
                : Column(
                    children: [
                      for (final account in items)
                        _BankAccountCard(
                          account: account,
                          onEdit: () => _openForm(context, ref, account),
                          onRemove: () => _remove(context, ref, account),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, [
    BankAccount? account,
  ]) async {
    final draft = await showDialog<BankAccountDraft>(
      context: context,
      builder: (context) => _BankAccountFormDialog(account: account),
    );
    if (draft == null || !context.mounted) return;

    try {
      final service = ref.read(bankAccountServiceProvider);
      if (account == null) {
        await service.create(draft);
      } else {
        await service.update(account.id, draft);
      }
      ref.invalidate(bankAccountsProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              account == null ? 'Bank account saved' : 'Bank account updated'),
        ),
      );
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save bank account: $error')),
      );
      ref.invalidate(bankAccountsProvider);
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    BankAccount account,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove bank account?'),
        content: Text(
          'Remove ${account.nickname ?? account.bankName} (${account.maskedIdentifier}) '
          'from this device? The saved identifier will also be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(bankAccountServiceProvider).remove(account.id);
      ref.invalidate(bankAccountsProvider);
    } on Object catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not remove bank account: $error')),
      );
      ref.invalidate(bankAccountsProvider);
    }
  }
}

class _BankAccountCard extends StatelessWidget {
  const _BankAccountCard({
    required this.account,
    required this.onEdit,
    required this.onRemove,
  });

  final BankAccount account;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: colorScheme.secondaryContainer,
            child: Icon(Icons.account_balance,
                color: colorScheme.onSecondaryContainer),
          ),
          title: Text(account.nickname?.isNotEmpty == true
              ? account.nickname!
              : account.bankName),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${account.bankName} · ${account.accountHolder}'),
              const SizedBox(height: 4),
              Text(
                account.requiresReentry
                    ? '${account.maskedIdentifier} · Re-enter identifier to use'
                    : account.maskedIdentifier,
                style: TextStyle(
                  color: account.requiresReentry
                      ? colorScheme.error
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          isThreeLine: true,
          trailing: PopupMenuButton<String>(
            tooltip: 'Account actions',
            onSelected: (action) {
              if (action == 'edit') onEdit();
              if (action == 'remove') onRemove();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit / re-enter')),
              PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ),
      ),
    );
  }
}

class _StorageNotice extends StatelessWidget {
  const _StorageNotice();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.shield_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Full account identifiers are stored securely on this device or browser profile. '
                'Backups contain masked details only; restored accounts require re-entry. '
                'Browser storage can be cleared, so keep a recent backup. Use localhost or HTTPS in a browser.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyAccounts extends StatelessWidget {
  const _EmptyAccounts();

  @override
  Widget build(BuildContext context) => const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.account_balance_outlined, size: 36),
              SizedBox(height: 10),
              Text('No saved bank accounts'),
              SizedBox(height: 4),
              Text('Add an account to reuse its masked details later.'),
            ],
          ),
        ),
      );
}

class _BankAccountFormDialog extends StatefulWidget {
  const _BankAccountFormDialog({this.account});

  final BankAccount? account;

  @override
  State<_BankAccountFormDialog> createState() => _BankAccountFormDialogState();
}

class _BankAccountFormDialogState extends State<_BankAccountFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _bankName;
  late final TextEditingController _accountHolder;
  late final TextEditingController _accountNumber;
  late final TextEditingController _nickname;
  late final TextEditingController _branch;

  @override
  void initState() {
    super.initState();
    _bankName = TextEditingController(text: widget.account?.bankName ?? '');
    _accountHolder =
        TextEditingController(text: widget.account?.accountHolder ?? '');
    _accountNumber = TextEditingController();
    _nickname = TextEditingController(text: widget.account?.nickname ?? '');
    _branch = TextEditingController(text: widget.account?.branch ?? '');
  }

  @override
  void dispose() {
    _bankName.dispose();
    _accountHolder.dispose();
    _accountNumber.dispose();
    _nickname.dispose();
    _branch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.account != null;
    return AlertDialog(
      title: Text(editing ? 'Edit bank account' : 'Add bank account'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _bankName,
                  decoration: const InputDecoration(labelText: 'Bank name'),
                  textCapitalization: TextCapitalization.words,
                  validator: _required,
                ),
                TextFormField(
                  controller: _accountHolder,
                  decoration:
                      const InputDecoration(labelText: 'Account holder'),
                  textCapitalization: TextCapitalization.words,
                  validator: _required,
                ),
                TextFormField(
                  controller: _accountNumber,
                  decoration: InputDecoration(
                    labelText: 'Account number or IBAN',
                    hintText: editing ? 'Re-enter the full identifier' : null,
                    helperText: 'Stored securely; never included in backups.',
                  ),
                  obscureText: true,
                  keyboardType: TextInputType.text,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 40,
                  validator: _required,
                ),
                TextFormField(
                  controller: _nickname,
                  decoration: const InputDecoration(
                    labelText: 'Nickname (optional)',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                TextFormField(
                  controller: _branch,
                  decoration: const InputDecoration(
                    labelText: 'Branch (optional)',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(editing ? 'Save and re-enter' : 'Save account'),
        ),
      ],
    );
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Required' : null;

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(BankAccountDraft(
      bankName: _bankName.text,
      accountHolder: _accountHolder.text,
      accountNumber: _accountNumber.text,
      nickname: _nickname.text,
      branch: _branch.text,
    ));
  }
}
