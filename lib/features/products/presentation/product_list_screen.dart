import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/theme/app_colors.dart';
import 'package:wm_app/core/theme/app_tokens.dart';
import 'package:wm_app/core/widgets/shared_widgets.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';

class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productListProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Products'),
        actions: [
          IconButton(
            tooltip: 'Add product',
            onPressed: () => context.push('/products/add'),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: AppTokens.space2),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space4,
              0,
              AppTokens.space4,
              AppTokens.space3,
            ),
            child: SearchBar(
              key: const ValueKey('product-search'),
              leading: const Icon(Icons.search_rounded),
              hintText: 'Search by name, brand, model, SKU or barcode',
              onChanged: (value) => setState(() => _searchQuery = value.trim()),
              elevation: const WidgetStatePropertyAll(0),
              backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
              side: const WidgetStatePropertyAll(
                BorderSide(color: AppColors.lightGray),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusMedium),
                ),
              ),
            ),
          ),
          Expanded(
            child: products.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => _ProductsError(
                onRetry: () => ref.invalidate(productListProvider),
              ),
              data: (items) {
                final query = _searchQuery.toLowerCase();
                final filtered = items.where((product) {
                  return query.isEmpty ||
                      product.name.toLowerCase().contains(query) ||
                      (product.brand?.toLowerCase().contains(query) ?? false) ||
                      (product.model?.toLowerCase().contains(query) ?? false) ||
                      (product.sku?.toLowerCase().contains(query) ?? false) ||
                      (product.barcode?.toLowerCase().contains(query) ?? false);
                }).toList(growable: false);

                if (items.isEmpty) {
                  return _EmptyProducts(
                    onAdd: () => context.push('/products/add'),
                  );
                }
                if (filtered.isEmpty) {
                  return const Center(child: Text('No matching products'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppTokens.space4,
                    0,
                    AppTokens.space4,
                    AppTokens.space8,
                  ),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: AppTokens.space2),
                  itemBuilder: (context, index) =>
                      _ProductTile(product: filtered[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final outOfStock = product.quantity <= 0;
    final lowStock = !outOfStock && product.quantity <= product.minStock;
    final status = outOfStock
        ? 'Out of stock'
        : lowStock
            ? 'Low stock'
            : 'In stock';

    return Card(
      key: ValueKey('product-row-${product.id}'),
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => context.push('/products/${product.id}'),
        borderRadius: BorderRadius.circular(AppTokens.radiusLarge),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.infoLight,
                  borderRadius: BorderRadius.circular(AppTokens.radiusMedium),
                ),
                child: const Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: Theme.of(context).textTheme.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppTokens.space1),
                    Text(
                      product.sku == null || product.sku!.isEmpty
                          ? 'No SKU'
                          : 'SKU: ${product.sku}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppTokens.space2),
                    StatusChip(
                      label: status,
                      color: outOfStock || lowStock
                          ? AppColors.error
                          : AppColors.success,
                    ),
                    const SizedBox(height: AppTokens.space3),
                    Wrap(
                      spacing: AppTokens.space6,
                      runSpacing: AppTokens.space2,
                      children: [
                        _ProductMeta(
                          label: 'Stock',
                          value: '${product.quantity} units',
                        ),
                        _ProductMeta(
                          label: 'Selling price',
                          value:
                              'PKR ${product.sellingPrice.toStringAsFixed(2)}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.mediumGray),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyProducts extends StatelessWidget {
  const _EmptyProducts({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.inventory_2_outlined, size: 48),
              const SizedBox(height: AppTokens.space3),
              Text('No products yet',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppTokens.space2),
              const Text('Add a product to start tracking your inventory.'),
              const SizedBox(height: AppTokens.space4),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Add Product'),
              ),
            ],
          ),
        ),
      );
}

class _ProductsError extends StatelessWidget {
  const _ProductsError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load products.'),
            const SizedBox(height: AppTokens.space3),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
}

class _ProductMeta extends StatelessWidget {
  const _ProductMeta({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(
          value,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: AppColors.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
