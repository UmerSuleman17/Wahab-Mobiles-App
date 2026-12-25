import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/theme/app_colors.dart';
import 'package:wm_app/features/inventory/presentation/product_variant_selector.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

/// Screen for removing stock from a product (PRD §10).
class StockOutScreen extends ConsumerStatefulWidget {
  const StockOutScreen({super.key, this.productId, this.variantId});

  final String? productId;
  final String? variantId;

  @override
  ConsumerState<StockOutScreen> createState() => _StockOutScreenState();
}

class _StockOutScreenState extends ConsumerState<StockOutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _notesController = TextEditingController();
  String? _selectedProductId;
  String? _selectedVariantId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedProductId = widget.productId;
    _selectedVariantId = widget.variantId;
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
      appBar: AppBar(title: const Text('Stock Out')),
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
                    onProductChanged: (id) => setState(() {
                      _selectedProductId = id;
                      _selectedVariantId = null;
                    }),
                    onVariantChanged: (id) =>
                        setState(() => _selectedVariantId = id),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _quantityController,
                decoration: const InputDecoration(
                  labelText: 'Quantity *',
                  hintText: 'Enter quantity to remove',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                key: const ValueKey('stock-out-quantity'),
                validator: _validateQuantity,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Reason / Notes',
                  hintText: 'e.g. Damaged, Expired, Sample',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving ? null : _submit,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.remove_circle_outline),
                label: Text(_saving ? 'Removing…' : 'Remove Stock'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.warning,
                ),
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
    final variant = readSelectedVariant(
      ref,
      _selectedProductId,
      _selectedVariantId,
    );
    if (variant != null && quantity > variant.quantity) {
      return 'Quantity exceeds selected variant stock.';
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
    if (product == null || variant == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a product and variant first.')),
      );
      return;
    }

    final quantity = double.parse(_quantityController.text.trim());
    final notes = _notesController.text.trim();
    setState(() => _saving = true);
    try {
      await ref.read(inventoryServiceProvider).moveStock(
            productId: product.id,
            variantId: variant.id,
            delta: -quantity,
            type: StockTransactionType.stockOut,
            unitPrice: variant.purchasePrice,
            reason: notes.isEmpty ? null : notes,
          );
      if (!mounted) return;
      _refresh(product.id);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stock removed successfully.')),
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

  String _errorMessage(Object error) => error is AppException
      ? error.message
      : 'Could not remove stock. Please try again.';
}
