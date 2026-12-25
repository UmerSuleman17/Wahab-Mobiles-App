import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/supplier_payments/providers/supplier_payment_providers.dart';
import 'package:wm_app/features/suppliers/providers/supplier_providers.dart';

class AddEditSupplierScreen extends ConsumerWidget {
  final String? supplierId;

  const AddEditSupplierScreen({super.key, this.supplierId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (supplierId == null) return const _SupplierForm();

    final supplier = ref.watch(supplierRecordProvider(supplierId!));
    return supplier.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Edit Supplier')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => Scaffold(
        appBar: AppBar(title: const Text('Edit Supplier')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load supplier.'),
              TextButton(
                onPressed: () =>
                    ref.invalidate(supplierRecordProvider(supplierId!)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (record) => _SupplierForm(
        key: ValueKey(record.id),
        supplier: record,
      ),
    );
  }
}

class _SupplierForm extends ConsumerStatefulWidget {
  const _SupplierForm({super.key, this.supplier});

  final Supplier? supplier;

  @override
  ConsumerState<_SupplierForm> createState() => _SupplierFormState();
}

class _SupplierFormState extends ConsumerState<_SupplierForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
    text: widget.supplier?.name ?? '',
  );
  late final _phoneController = TextEditingController(
    text: widget.supplier?.phone ?? '',
  );
  late final _emailController = TextEditingController(
    text: widget.supplier?.email ?? '',
  );
  late final _addressController = TextEditingController(
    text: widget.supplier?.address ?? '',
  );
  late final _notesController = TextEditingController(
    text: widget.supplier?.notes ?? '',
  );
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);

    try {
      final name = _nameController.text.trim();
      final supplierId = widget.supplier?.id;
      if (supplierId == null) {
        await ref.read(supplierServiceProvider).create(
              name: name,
              phone: _nameOrNull(_phoneController.text),
              email: _nameOrNull(_emailController.text),
              address: _nameOrNull(_addressController.text),
              notes: _nameOrNull(_notesController.text),
            );
      } else {
        await ref.read(supplierServiceProvider).update(
              supplierId,
              name: name,
              phone: _nameOrNull(_phoneController.text),
              email: _nameOrNull(_emailController.text),
              address: _nameOrNull(_addressController.text),
              notes: _nameOrNull(_notesController.text),
            );
      }

      ref.invalidate(supplierAccountsProvider);
      ref.invalidate(productListProvider);
      ref.invalidate(productSuppliersProvider);
      ref.invalidate(supplierPaymentOptionsProvider);
      if (supplierId != null) {
        ref.invalidate(supplierRecordProvider(supplierId));
        ref.invalidate(supplierOverviewProvider(supplierId));
      }
      if (mounted) context.pop();
    } catch (error) {
      final message = error is AppException
          ? error.message
          : 'Could not save the supplier. Please try again.';
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.supplier != null;
    return PopScope<Object?>(
      canPop: !_isSaving,
      child: Scaffold(
        appBar:
            AppBar(title: Text(isEditing ? 'Edit Supplier' : 'Add Supplier')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Expanded(
                  child: AbsorbPointer(
                    absorbing: _isSaving,
                    child: Form(
                      key: _formKey,
                      child: ListView(
                        children: [
                          TextFormField(
                            key: const ValueKey('supplier-name'),
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Supplier name *',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                    ? 'Enter the supplier name.'
                                    : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const ValueKey('supplier-phone'),
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const ValueKey('supplier-email'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              border: OutlineInputBorder(),
                            ),
                            validator: (value) {
                              final email = value?.trim() ?? '';
                              if (email.isNotEmpty &&
                                  !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                      .hasMatch(email)) {
                                return 'Enter a valid email address.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const ValueKey('supplier-address'),
                            controller: _addressController,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Address',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            key: const ValueKey('supplier-notes'),
                            controller: _notesController,
                            textCapitalization: TextCapitalization.sentences,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Notes',
                              alignLabelWithHint: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('save-supplier'),
                    onPressed: _isSaving ? null : _save,
                    child: Text(_isSaving ? 'Saving…' : 'Save Supplier'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? _nameOrNull(String value) {
  final normalized = value.trim();
  return normalized.isEmpty ? null : normalized;
}
