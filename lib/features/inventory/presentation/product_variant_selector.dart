import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';

/// Shared product and exact-variant selection for manual stock movements.
class ProductVariantSelector extends ConsumerWidget {
  const ProductVariantSelector({
    required this.productId,
    required this.variantId,
    required this.onProductChanged,
    required this.onVariantChanged,
    this.stockLabel = 'Available stock',
    this.showPurchasePrice = true,
    super.key,
  });

  final String? productId;
  final String? variantId;
  final ValueChanged<String?> onProductChanged;
  final ValueChanged<String?> onVariantChanged;
  final String stockLabel;
  final bool showPurchasePrice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productListProvider);
    Product? selectedProduct;
    for (final product in products.asData?.value ?? const <Product>[]) {
      if (product.id == productId) {
        selectedProduct = product;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        products.when(
          loading: () => const InputDecorator(
            decoration: InputDecoration(labelText: 'Product *'),
            child: LinearProgressIndicator(),
          ),
          error: (error, stack) => _LoadError(
            message: 'Could not load products.',
            onRetry: () => ref.invalidate(productListProvider),
            retryKey: const ValueKey('stock-product-retry'),
          ),
          data: (items) => items.isEmpty
              ? const InputDecorator(
                  decoration: InputDecoration(labelText: 'Product *'),
                  child: Text('No products available. Add a product first.'),
                )
              : DropdownButtonFormField<String>(
                  key: const ValueKey('stock-product-selector'),
                  value: items.any((product) => product.id == productId)
                      ? productId
                      : null,
                  decoration: const InputDecoration(labelText: 'Product *'),
                  items: items
                      .map(
                        (product) => DropdownMenuItem(
                          value: product.id,
                          child: Text(product.name),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: onProductChanged,
                  validator: (value) =>
                      value == null ? 'Select a product.' : null,
                ),
        ),
        const SizedBox(height: 12),
        if (selectedProduct != null)
          _VariantField(
            productId: selectedProduct.id,
            variantId: variantId,
            stockLabel: stockLabel,
            showPurchasePrice: showPurchasePrice,
            onChanged: onVariantChanged,
          ),
      ],
    );
  }
}

class _VariantField extends ConsumerWidget {
  const _VariantField({
    required this.productId,
    required this.variantId,
    required this.stockLabel,
    required this.showPurchasePrice,
    required this.onChanged,
  });

  final String productId;
  final String? variantId;
  final String stockLabel;
  final bool showPurchasePrice;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final variants = ref.watch(productVariantsProvider(productId));
    final rows = variants.asData?.value ?? const <ProductVariant>[];
    final selected = _selectedVariant(rows, variantId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        variants.when(
          loading: () => const InputDecorator(
            decoration: InputDecoration(labelText: 'Variant *'),
            child: LinearProgressIndicator(),
          ),
          error: (error, stack) => _LoadError(
            message: 'Could not load variants.',
            onRetry: () => ref.invalidate(productVariantsProvider(productId)),
            retryKey: const ValueKey('stock-variant-retry'),
          ),
          data: (items) => items.isEmpty
              ? const InputDecorator(
                  decoration: InputDecoration(labelText: 'Variant *'),
                  child: Text('No variants are available for this product.'),
                )
              : DropdownButtonFormField<String>(
                  key: const ValueKey('stock-variant-selector'),
                  value: selected?.id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Variant *'),
                  items: items
                      .map(
                        (variant) => DropdownMenuItem(
                          value: variant.id,
                          child: Text(
                            productVariantLabel(variant),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: onChanged,
                  validator: (value) =>
                      value == null ? 'Select a variant.' : null,
                ),
        ),
        if (selected != null) ...[
          const SizedBox(height: 8),
          Text('$stockLabel: ${_formatQuantity(selected.quantity)}'),
          if (showPurchasePrice)
            Text(
              'Purchase price: ${selected.purchasePrice.toStringAsFixed(2)}',
            ),
        ],
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({
    required this.message,
    required this.onRetry,
    required this.retryKey,
  });

  final String message;
  final VoidCallback onRetry;
  final Key retryKey;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(message)),
          IconButton(
            key: retryKey,
            tooltip: 'Retry',
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
          ),
        ],
      );
}

Product? readSelectedProduct(WidgetRef ref, String? productId) {
  if (productId == null) return null;
  final products = ref.read(productListProvider).asData?.value;
  if (products == null) return null;
  for (final product in products) {
    if (product.id == productId) return product;
  }
  return null;
}

ProductVariant? readSelectedVariant(
  WidgetRef ref,
  String? productId,
  String? variantId,
) {
  if (productId == null) return null;
  final variants = ref.read(productVariantsProvider(productId)).asData?.value ??
      const <ProductVariant>[];
  return _selectedVariant(variants, variantId);
}

ProductVariant? _selectedVariant(
  List<ProductVariant> variants,
  String? variantId,
) {
  if (variants.isEmpty) return null;
  for (final variant in variants) {
    if (variant.id == variantId) return variant;
  }
  for (final variant in variants) {
    if (variant.isDefault) return variant;
  }
  return variants.first;
}

String _formatQuantity(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';
