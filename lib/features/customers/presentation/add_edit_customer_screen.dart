import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/features/customers/providers/customer_providers.dart';

class AddEditCustomerScreen extends ConsumerWidget {
  const AddEditCustomerScreen({super.key, this.customerId});

  final String? customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (customerId == null) return const _CustomerForm();

    final customer = ref.watch(customerRecordProvider(customerId!));
    return customer.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Edit Customer')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => Scaffold(
        appBar: AppBar(title: const Text('Edit Customer')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load customer.'),
              TextButton(
                onPressed: () =>
                    ref.invalidate(customerRecordProvider(customerId!)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (record) => _CustomerForm(
        key: ValueKey('edit-customer-${record.id}'),
        customer: record,
      ),
    );
  }
}

class _CustomerForm extends ConsumerStatefulWidget {
  const _CustomerForm({super.key, this.customer});

  final Customer? customer;

  @override
  ConsumerState<_CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends ConsumerState<_CustomerForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController =
      TextEditingController(text: widget.customer?.name ?? '');
  late final _phoneController =
      TextEditingController(text: widget.customer?.phone ?? '');
  late final _addressController =
      TextEditingController(text: widget.customer?.address ?? '');
  late final _notesController =
      TextEditingController(text: widget.customer?.notes ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final id = widget.customer?.id;
      if (id == null) {
        await ref.read(customerServiceProvider).create(
              name: _nameController.text,
              phone: _phoneController.text,
              address: _addressController.text,
              notes: _notesController.text,
            );
      } else {
        await ref.read(customerServiceProvider).update(
              id,
              name: _nameController.text,
              phone: _phoneController.text,
              address: _addressController.text,
              notes: _notesController.text,
            );
        ref.invalidate(customerRecordProvider(id));
        ref.invalidate(customerOverviewProvider(id));
      }
      ref.invalidate(customerAccountsProvider);
      if (mounted) context.pop(true);
    } on Object catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not save the customer. Please try again.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.customer != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit Customer' : 'Add Customer')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                key: const ValueKey('customer-name'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Customer name *'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a customer name.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('customer-phone'),
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'WhatsApp/mobile number *'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a phone number.'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('customer-address'),
                controller: _addressController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Address'),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('customer-notes'),
                controller: _notesController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Notes'),
                maxLines: 3,
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('save-customer'),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save Customer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
