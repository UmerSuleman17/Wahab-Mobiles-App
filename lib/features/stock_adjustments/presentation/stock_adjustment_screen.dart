import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/inventory/presentation/product_variant_selector.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class StockAdjustmentScreen extends ConsumerStatefulWidget {
  const StockAdjustmentScreen({super.key, this.productId});

  final String? productId;

  @override
  ConsumerState<StockAdjustmentScreen> createState() =>
      _StockAdjustmentScreenState();
}

class _StockAdjustmentScreenState extends ConsumerState<StockAdjustmentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _notesController = TextEditingController();
  bool _isIncrease = true;
  bool _saving = false;
  String? _selectedProductId;
  String? _selectedVariantId;
  AdjustmentReason? _selectedReason;

  @override
  void initState() {
    super.initState();
    _selectedProductId = widget.productId;
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stock Adjustment')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ProductVariantSelector(
                    productId: _selectedProductId,
                    variantId: _selectedVariantId,
                    stockLabel: 'Current stock',
                    onProductChanged: (id) => setState(() {
                      _selectedProductId = id;
                      _selectedVariantId = null;
                    }),
                    onVariantChanged: (id) =>
                        setState(() => _selectedVariantId = id),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  const Text('Direction:'),
                  ChoiceChip(
                    key: const ValueKey('stock-adjustment-increase'),
                    label: const Text('Increase'),
                    selected: _isIncrease,
                    onSelected: (selected) {
                      if (selected) setState(() => _isIncrease = true);
                    },
                  ),
                  ChoiceChip(
                    key: const ValueKey('stock-adjustment-decrease'),
                    label: const Text('Decrease'),
                    selected: !_isIncrease,
                    onSelected: (selected) {
                      if (selected) setState(() => _isIncrease = false);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('stock-adjustment-quantity'),
                controller: _quantityController,
                decoration: const InputDecoration(labelText: 'Quantity *'),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: _validateQuantity,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AdjustmentReason>(
                key: const ValueKey('stock-adjustment-reason'),
                value: _selectedReason,
                decoration: const InputDecoration(labelText: 'Reason *'),
                items: AdjustmentReason.values
                    .map(
                      (reason) => DropdownMenuItem(
                        value: reason,
                        child: Text(_reasonLabel(reason)),
                      ),
                    )
                    .toList(growable: false),
                onChanged: (reason) => setState(() => _selectedReason = reason),
                validator: (reason) =>
                    reason == null ? 'Select an adjustment reason.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'Add context for the audit history',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? 'Saving…' : 'Submit Adjustment'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _validateQuantity(String? raw) {
    final quantity = double.tryParse(raw?.trim() ?? '');
    if (quantity == null || !quantity.isFinite || quantity <= 0) {
      return 'Enter a valid quantity greater than zero.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final product = readSelectedProduct(ref, _selectedProductId);
    final variant = readSelectedVariant(
      ref,
      _selectedProductId,
      _selectedVariantId,
    );
    final reason = _selectedReason;
    if (product == null || variant == null || reason == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a product, variant, and reason.')),
      );
      return;
    }

    final quantity = double.parse(_quantityController.text.trim());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm Adjustment'),
        content: Text(
          'Are you sure you want to ${_isIncrease ? 'increase' : 'decrease'} '
          '${product.name} · ${productVariantLabel(variant)} by '
          '${_formatQuantity(quantity)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final notes = _notesController.text.trim();
    setState(() => _saving = true);
    try {
      await ref.read(stockAdjustmentServiceProvider).adjustStock(
            product.id,
            quantity,
            _isIncrease,
            _reasonLabel(reason),
            notes: notes.isEmpty ? null : notes,
            variantId: variant.id,
          );
      if (!mounted) return;
      _refresh(product.id);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stock adjustment saved.')),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errorMessage(error))),
      );
    }
  }

  void _refresh(String productId) {
    ref.invalidate(productListProvider);
    ref.invalidate(productByIdProvider(productId));
    ref.invalidate(productVariantsProvider(productId));
    ref.invalidate(productStockHistoryProvider(productId));
    ref.invalidate(transactionHistoryProvider);
  }

  String _reasonLabel(AdjustmentReason reason) => switch (reason) {
        AdjustmentReason.damaged => 'Damaged',
        AdjustmentReason.lost => 'Lost',
        AdjustmentReason.missing => 'Missing',
        AdjustmentReason.found => 'Found',
        AdjustmentReason.manualCorrection => 'Manual correction',
        AdjustmentReason.stockCount => 'Stock count',
        AdjustmentReason.other => 'Other',
      };

  String _formatQuantity(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';

  String _errorMessage(Object error) => error is AppException
      ? error.message
      : 'Could not save the stock adjustment. Please try again.';
}
