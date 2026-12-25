import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/products/presentation/product_variant_editor_dialog.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';

class ProductDetailScreen extends ConsumerWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = ref.watch(productByIdProvider(productId));
    final history = ref.watch(productStockHistoryProvider(productId));
    final variants = ref.watch(productVariantsProvider(productId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Product Details'),
        actions: [
          IconButton(
            tooltip: 'Edit product',
            icon: const Icon(Icons.edit),
            onPressed: () => context.push('/products/$productId/edit'),
          ),
        ],
      ),
      body: product.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _LoadError(
          message: 'Could not load this product.',
          onRetry: () => ref.invalidate(productByIdProvider(productId)),
        ),
        data: (item) => _ProductDetails(
          product: item,
          category: item.categoryId == null
              ? null
              : ref.watch(productCategoryProvider(item.categoryId!)),
          supplier: item.supplierId == null
              ? null
              : ref.watch(productSupplierProvider(item.supplierId!)),
          history: history,
          variants: variants,
          onRetryHistory: () =>
              ref.invalidate(productStockHistoryProvider(productId)),
        ),
      ),
    );
  }
}

class _ProductDetails extends StatelessWidget {
  const _ProductDetails({
    required this.product,
    required this.category,
    required this.supplier,
    required this.history,
    required this.variants,
    required this.onRetryHistory,
  });

  final Product product;
  final AsyncValue<Category>? category;
  final AsyncValue<Supplier?>? supplier;
  final AsyncValue<List<StockTransaction>> history;
  final AsyncValue<List<ProductVariant>> variants;
  final VoidCallback onRetryHistory;

  @override
  Widget build(BuildContext context) {
    final variantsById = {
      for (final variant in variants.asData?.value ?? const <ProductVariant>[])
        variant.id: variant,
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(product.name, style: Theme.of(context).textTheme.headlineSmall),
          if (ProductType.fromStorage(product.productType) ==
              ProductType.mobilePhone) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mobile Specifications',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    _DetailRow(
                        label: 'Brand', value: _valueOrDash(product.brand)),
                    const Divider(),
                    _DetailRow(
                        label: 'Model', value: _valueOrDash(product.model)),
                    const Divider(),
                    _DetailRow(label: 'RAM', value: _valueOrDash(product.ram)),
                    const Divider(),
                    _DetailRow(
                        label: 'Storage', value: _valueOrDash(product.storage)),
                    const Divider(),
                    _DetailRow(
                        label: 'Color', value: _valueOrDash(product.color)),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (category case final categoryState?) ...[
                    categoryState.when(
                      loading: () => const _DetailRow(
                        label: 'Category',
                        value: 'Loading...',
                      ),
                      error: (error, stackTrace) => const _DetailRow(
                        label: 'Category',
                        value: 'Unavailable',
                      ),
                      data: (value) => _DetailRow(
                        label: 'Category',
                        value: value.name,
                      ),
                    ),
                    const Divider(),
                  ],
                  _DetailRow(label: 'SKU', value: _valueOrDash(product.sku)),
                  const Divider(),
                  _DetailRow(
                    label: 'Barcode',
                    value: _valueOrDash(product.barcode),
                  ),
                  if (product.supplierId != null && supplier != null) ...[
                    const Divider(),
                    supplier!.when(
                      loading: () => const _DetailRow(
                        label: 'Supplier',
                        value: 'Loading...',
                      ),
                      error: (error, stackTrace) => const _DetailRow(
                        label: 'Supplier',
                        value: 'Unavailable',
                      ),
                      data: (value) => _DetailRow(
                        label: 'Supplier',
                        value: value?.name ?? 'Unknown supplier',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _infoCard('Purchase Price', product.purchasePrice),
              ),
              const SizedBox(width: 10),
              Expanded(child: _infoCard('Selling Price', product.sellingPrice)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _infoCard('Current Stock', product.quantity)),
              const SizedBox(width: 10),
              Expanded(child: _infoCard('Min Stock', product.minStock)),
            ],
          ),
          const SizedBox(height: 14),
          _ProductVariantSection(product: product),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => context.push(
                    '/stock-in?productId=${Uri.encodeQueryComponent(product.id)}',
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('Stock In'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push(
                    '/stock-out?productId=${Uri.encodeQueryComponent(product.id)}',
                  ),
                  icon: const Icon(Icons.remove),
                  label: const Text('Stock Out'),
                ),
              ),
            ],
          ),
          if (product.notes?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: 20),
            Text('Notes', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(product.notes!.trim()),
          ],
          const SizedBox(height: 20),
          Text('Stock History', style: Theme.of(context).textTheme.titleLarge),
          history.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stack) => _LoadError(
              message: 'Could not load stock history.',
              onRetry: onRetryHistory,
            ),
            data: (transactions) => transactions.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('No stock movements recorded.'),
                  )
                : Column(
                    children: transactions.map((transaction) {
                      final variantId = transaction.variantId;
                      final variant =
                          variantId == null ? null : variantsById[variantId];
                      final variantLabel = variantId == null
                          ? 'Variant not recorded'
                          : variant == null
                              ? 'Variant info unavailable'
                              : productVariantLabel(variant);
                      return _StockHistoryTile(
                        transaction: transaction,
                        variantLabel: variantLabel,
                      );
                    }).toList(growable: false),
                  ),
          ),
        ],
      ),
    );
  }

  String _valueOrDash(String? value) =>
      value == null || value.trim().isEmpty ? '—' : value;

  Widget _infoCard(String title, num value) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Text(title, style: const TextStyle(fontSize: 12)),
              Text(
                title.endsWith('Price')
                    ? 'PKR ${value.toStringAsFixed(2)}'
                    : value.toString(),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
}

enum _VariantAction { edit, remove }

class _ProductVariantSection extends ConsumerWidget {
  const _ProductVariantSection({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final variants = ref.watch(productVariantsProvider(product.id));
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Variants',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _edit(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            variants.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, stack) => Row(
                children: [
                  const Expanded(child: Text('Could not load variants.')),
                  IconButton(
                    tooltip: 'Retry',
                    onPressed: () =>
                        ref.invalidate(productVariantsProvider(product.id)),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              data: (rows) => rows.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('No variants have been saved.'),
                    )
                  : Column(
                      children: rows
                          .map((variant) => _variantTile(
                                context,
                                ref,
                                variant,
                              ))
                          .toList(growable: false),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _variantTile(
    BuildContext context,
    WidgetRef ref,
    ProductVariant variant,
  ) {
    final specifications = <String?>[
      if (variant.ram?.trim().isNotEmpty ?? false)
        '${ProductType.fromStorage(product.productType) == ProductType.mobilePhone ? 'RAM' : 'Option'} ${variant.ram}',
      if (variant.storage?.trim().isNotEmpty ?? false)
        '${ProductType.fromStorage(product.productType) == ProductType.mobilePhone ? 'Storage' : 'Option'} ${variant.storage}',
      if (variant.color?.trim().isNotEmpty ?? false) 'Color ${variant.color}',
      if (variant.sku?.trim().isNotEmpty ?? false) 'SKU ${variant.sku}',
      if (variant.barcode?.trim().isNotEmpty ?? false)
        'Barcode ${variant.barcode}',
    ].whereType<String>().toList(growable: false);
    final title = variant.isDefault
        ? 'Default variant'
        : [variant.ram, variant.storage, variant.color]
            .where((value) => value?.trim().isNotEmpty ?? false)
            .join(' · ');
    final subtitle = [
      if (specifications.isNotEmpty) specifications.join(' · '),
      'Stock ${variant.quantity}',
      'Buy PKR ${variant.purchasePrice.toStringAsFixed(2)}',
      'Sell PKR ${variant.sellingPrice.toStringAsFixed(2)}',
      'Min ${variant.minStock}',
    ].join('  ·  ');
    return ListTile(
      key: ValueKey('variant-row-${variant.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        variant.isDefault ? Icons.inventory_2_outlined : Icons.tune,
      ),
      title: Text(
        title.isEmpty
            ? (variant.sku?.trim().isNotEmpty == true
                ? variant.sku!
                : 'Variant')
            : title,
      ),
      subtitle: Text(subtitle),
      isThreeLine: specifications.isNotEmpty,
      trailing: PopupMenuButton<_VariantAction>(
        key: ValueKey('variant-actions-${variant.id}'),
        tooltip: 'Variant actions',
        onSelected: (action) {
          if (action == _VariantAction.edit) {
            _edit(context, ref, variant: variant);
          } else {
            _remove(context, ref, variant);
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(
            value: _VariantAction.edit,
            child: Text('Edit'),
          ),
          if (!variant.isDefault)
            const PopupMenuItem(
              value: _VariantAction.remove,
              child: Text('Remove'),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, {
    ProductVariant? variant,
  }) async {
    final result = await showDialog<ProductVariantEditorResult>(
      context: context,
      builder: (context) => ProductVariantEditorDialog(
        isMobilePhone: ProductType.fromStorage(product.productType) ==
            ProductType.mobilePhone,
        variant: variant,
        defaultPurchasePrice: product.purchasePrice,
        defaultSellingPrice: product.sellingPrice,
        defaultMinStock: product.minStock,
      ),
    );
    if (result == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      if (variant == null) {
        await ref.read(productVariantServiceProvider).create(
              productId: product.id,
              input: result.input,
              openingQuantity: result.openingQuantity,
            );
      } else {
        await ref.read(productVariantServiceProvider).update(
              productId: product.id,
              variantId: variant.id,
              input: result.input,
            );
      }
      _refresh(ref);
      messenger.showSnackBar(
        SnackBar(
            content:
                Text(variant == null ? 'Variant added.' : 'Variant updated.')),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(_errorMessage(error))),
      );
    }
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    ProductVariant variant,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove variant?'),
        content: const Text(
          'Only a variant with zero stock and no transaction history can be removed. Financial and stock history is kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(productVariantServiceProvider).remove(
            productId: product.id,
            variantId: variant.id,
          );
      _refresh(ref);
      messenger.showSnackBar(const SnackBar(content: Text('Variant removed.')));
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(_errorMessage(error))),
      );
    }
  }

  void _refresh(WidgetRef ref) {
    ref.invalidate(productVariantsProvider(product.id));
    ref.invalidate(productByIdProvider(product.id));
    ref.invalidate(productListProvider);
    ref.invalidate(productStockHistoryProvider(product.id));
  }

  String _errorMessage(Object error) => error is AppException
      ? error.message
      : 'Could not save the variant. Please try again.';
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Flexible(child: Text(value, textAlign: TextAlign.end))
        ],
      );
}

class _StockHistoryTile extends StatelessWidget {
  const _StockHistoryTile({
    required this.transaction,
    required this.variantLabel,
  });

  final StockTransaction transaction;
  final String variantLabel;

  @override
  Widget build(BuildContext context) {
    final type = transaction.type >= 0 &&
            transaction.type < StockTransactionType.values.length
        ? StockTransactionType.values[transaction.type]
        : null;
    final isIncoming = transaction.quantity > 0;
    final icon = isIncoming ? Icons.arrow_downward : Icons.arrow_upward;
    final color = isIncoming ? Colors.green : Colors.red;
    final label = switch (type) {
      StockTransactionType.stockIn => 'Stock In',
      StockTransactionType.stockOut => 'Stock Out',
      StockTransactionType.adjustment => 'Adjustment',
      StockTransactionType.saleReturn => 'Sale Return',
      StockTransactionType.purchaseReturn => 'Purchase Return',
      null => 'Stock Movement',
    };
    final signedQuantity = transaction.quantity > 0
        ? '+${transaction.quantity}'
        : transaction.quantity.toString();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(label),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Variant: $variantLabel'),
          Text([
            MaterialLocalizations.of(context)
                .formatMediumDate(transaction.createdAt),
            if (transaction.reason?.trim().isNotEmpty ?? false)
              transaction.reason!.trim(),
          ].join(' · ')),
        ],
      ),
      isThreeLine: true,
      trailing: Text(
        signedQuantity,
        style: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
}
