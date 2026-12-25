import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/inventory/presentation/product_variant_selector.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

/// Screen for adding stock to a product (PRD §9).
class StockInScreen extends ConsumerStatefulWidget {
  const StockInScreen({super.key, this.productId, this.variantId});

  final String? productId;
  final String? variantId;

  @override
  ConsumerState<StockInScreen> createState() => _StockInScreenState();
}

class _StockInScreenState extends ConsumerState<StockInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _unitPriceController = TextEditingController();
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
    _unitPriceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Stock In')),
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
                  hintText: 'Enter quantity to add',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                key: const ValueKey('stock-in-quantity'),
                validator: _validateQuantity,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _unitPriceController,
                decoration: const InputDecoration(
                  labelText: 'Unit Price (optional)',
                  hintText: 'Uses the selected variant purchase price',
                ),
                key: const ValueKey('stock-in-unit-price'),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: _validateUnitPrice,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  hintText: 'Optional notes',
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
                    : const Icon(Icons.add_circle_outline),
                label: Text(_saving ? 'Adding…' : 'Add Stock'),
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

  String? _validateUnitPrice(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final price = double.tryParse(raw.trim());
    if (price == null || !price.isFinite || price < 0) {
      return 'Enter a valid unit price of zero or more.';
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
    final rawPrice = _unitPriceController.text.trim();
    final unitPrice =
        rawPrice.isEmpty ? variant.purchasePrice : double.parse(rawPrice);
    final notes = _notesController.text.trim();
    setState(() => _saving = true);
    try {
      await ref.read(inventoryServiceProvider).moveStock(
            productId: product.id,
            variantId: variant.id,
            delta: quantity,
            type: StockTransactionType.stockIn,
            unitPrice: unitPrice,
            reason: notes.isEmpty ? null : notes,
          );
      if (!mounted) return;
      _refresh(product.id);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stock added successfully.')),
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
      : 'Could not add stock. Please try again.';
}
