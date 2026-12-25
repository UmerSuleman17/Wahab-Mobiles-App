import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';
import 'package:wm_app/features/scanner/providers/scanner_providers.dart';

class ManualBarcodeEntrySheet extends ConsumerStatefulWidget {
  const ManualBarcodeEntrySheet({
    required this.onViewProduct,
    required this.onStockIn,
    required this.onStockOut,
    required this.onEditProduct,
    required this.onAddProduct,
    required this.onRetryScan,
    this.onAddToSale,
    this.initialCode,
    this.searchImmediately = false,
    super.key,
  });

  final Future<void> Function(String productId) onViewProduct;
  final Future<void> Function(String productId, String? variantId) onStockIn;
  final Future<void> Function(String productId, String? variantId) onStockOut;
  final Future<void> Function(String productId) onEditProduct;
  final Future<void> Function(String barcode) onAddProduct;
  final VoidCallback onRetryScan;
  final ValueChanged<ProductLookupResult>? onAddToSale;
  final String? initialCode;
  final bool searchImmediately;

  @override
  ConsumerState<ManualBarcodeEntrySheet> createState() =>
      _ManualBarcodeEntrySheetState();
}

class _ManualBarcodeEntrySheetState
    extends ConsumerState<ManualBarcodeEntrySheet> {
  late final TextEditingController _codeController =
      TextEditingController(text: widget.initialCode ?? '');
  ProductLookupResult? _lookup;
  String? _errorMessage;
  bool _didSearch = false;
  bool _isSearching = false;
  int _searchGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (widget.searchImmediately) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _search());
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final generation = ++_searchGeneration;
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _didSearch = false;
        _lookup = null;
        _errorMessage = 'Enter a barcode or SKU to search.';
        _isSearching = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _didSearch = false;
      _lookup = null;
      _errorMessage = null;
    });

    try {
      ref.invalidate(productLookupProvider(code));
      final lookup = await ref.read(productLookupProvider(code).future);
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _lookup = lookup;
        _didSearch = true;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted || generation != _searchGeneration) return;
      setState(() {
        _isSearching = false;
        _errorMessage = 'Could not search products. Please try again.';
      });
    }
  }

  void _handleCodeChanged(String _) {
    _searchGeneration++;
    setState(() {
      _didSearch = false;
      _isSearching = false;
      _lookup = null;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lookup = _lookup;
    final product = lookup?.product;
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Enter barcode or SKU',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('manual-barcode-field'),
                controller: _codeController,
                autofocus: !widget.searchImmediately,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                onChanged: _handleCodeChanged,
                decoration: const InputDecoration(
                  labelText: 'Barcode or SKU',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _isSearching ? null : _search,
                icon: _isSearching
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: const Text('Search'),
              ),
              if (_errorMessage case final message?) ...[
                const SizedBox(height: 12),
                Text(message,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              if (_didSearch && product != null) ...[
                const SizedBox(height: 16),
                _ProductLookupResult(lookup: lookup!),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => widget.onViewProduct(product.id),
                  child: const Text('View Product'),
                ),
                const SizedBox(height: 8),
                if (widget.onAddToSale case final onAddToSale?) ...[
                  FilledButton.icon(
                    key: const ValueKey('scanner-add-to-sale'),
                    onPressed: () => onAddToSale(lookup),
                    icon: const Icon(Icons.add_shopping_cart),
                    label: const Text('Add to Sale'),
                  ),
                  const SizedBox(height: 8),
                ],
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          widget.onStockIn(product.id, lookup.variant?.id),
                      icon: const Icon(Icons.add),
                      label: const Text('Stock In'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          widget.onStockOut(product.id, lookup.variant?.id),
                      icon: const Icon(Icons.remove),
                      label: const Text('Stock Out'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => widget.onEditProduct(product.id),
                      icon: const Icon(Icons.edit),
                      label: const Text('Edit Product'),
                    ),
                  ],
                ),
              ] else if (_didSearch) ...[
                const SizedBox(height: 12),
                const Text('Product not found'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () =>
                      widget.onAddProduct(_codeController.text.trim()),
                  icon: const Icon(Icons.add),
                  label: const Text('Add New Product'),
                ),
                TextButton.icon(
                  onPressed: widget.onRetryScan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan Again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductLookupResult extends StatelessWidget {
  const _ProductLookupResult({required this.lookup});

  final ProductLookupResult lookup;

  @override
  Widget build(BuildContext context) {
    final product = lookup.product;
    final variant = lookup.variant;
    final sku = variant == null ? product.sku : variant.sku;
    final barcode = variant == null ? product.barcode : variant.barcode;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(product.name, style: Theme.of(context).textTheme.titleMedium),
            if (variant != null)
              Text('Variant: ${productVariantLabel(variant)}'),
            if (sku?.trim().isNotEmpty ?? false) Text('SKU: ${sku!.trim()}'),
            if (barcode?.trim().isNotEmpty ?? false)
              Text('Barcode: ${barcode!.trim()}'),
            Text('Stock: ${variant?.quantity ?? product.quantity}'),
            Text(
              'Selling price: '
              '${(variant?.sellingPrice ?? product.sellingPrice).toStringAsFixed(2)}',
            ),
          ],
        ),
      ),
    );
  }
}
