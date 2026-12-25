import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/theme/app_colors.dart';
import 'package:wm_app/core/theme/app_tokens.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/core/widgets/shared_widgets.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _categoryId;
  _StockFilter _stockFilter = _StockFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productListProvider);
    final categories = ref.watch(productCategoriesProvider);
    final categoryRows = categories.asData?.value ?? const <Category>[];
    final categoryExists =
        categoryRows.any((category) => category.id == _categoryId);
    final selectedCategoryId = categoryExists ? _categoryId : null;
    final currency = ref.watch(businessCurrencyProvider).asData?.value ?? 'PKR';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Inventory'),
        actions: [
          IconButton(
            tooltip: 'Scan product',
            onPressed: () => context.push('/scanner'),
            icon: const Icon(Icons.qr_code_scanner),
          ),
          IconButton(
            tooltip: 'Add product',
            onPressed: () => context.push('/products/add'),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: AppTokens.space2),
        ],
      ),
      body: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => AppErrorWidget(
          message: 'Could not load inventory.',
          onRetry: () => ref.invalidate(productListProvider),
        ),
        data: (items) => _inventoryBody(
          items,
          categories,
          categoryRows,
          selectedCategoryId,
          currency,
        ),
      ),
    );
  }

  Widget _inventoryBody(
    List<Product> items,
    AsyncValue<List<Category>> categories,
    List<Category> categoryRows,
    String? selectedCategoryId,
    String currency,
  ) {
    final query = _searchQuery.toLowerCase();
    final filtered = items.where((product) {
      final matchesQuery = query.isEmpty ||
          [
            product.name,
            product.brand,
            product.model,
            product.sku,
            product.barcode,
          ].whereType<String>().any(
                (value) => value.toLowerCase().contains(query),
              );
      final matchesCategory = selectedCategoryId == null ||
          product.categoryId == selectedCategoryId;
      final outOfStock = product.quantity <= 0;
      final lowStock = !outOfStock && product.quantity <= product.minStock;
      final matchesStatus = switch (_stockFilter) {
        _StockFilter.all => true,
        _StockFilter.lowStock => lowStock,
        _StockFilter.outOfStock => outOfStock,
      };
      return matchesQuery && matchesCategory && matchesStatus;
    }).toList(growable: false);

    final lowStockCount = items
        .where((product) =>
            product.quantity > 0 && product.quantity <= product.minStock)
        .length;
    final outOfStockCount =
        items.where((product) => product.quantity <= 0).length;
    final totalUnits =
        items.fold<double>(0, (total, product) => total + product.quantity);
    final categoriesById = {for (final row in categoryRows) row.id: row.name};

    return CustomScrollView(
      key: const ValueKey('inventory-scroll'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space4,
            AppTokens.space3,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Stock overview',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppTokens.space3),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = AppTokens.space3;
                    final tileWidth = (constraints.maxWidth - gap) / 2;
                    final overview = [
                      _InventoryMetric(
                        key: const ValueKey('inventory-metric-products'),
                        value: NumberFormat('#,##0').format(items.length),
                        label: 'Products',
                        icon: Icons.inventory_2_outlined,
                        color: AppColors.primaryBlue,
                      ),
                      _InventoryMetric(
                        key: const ValueKey('inventory-metric-units'),
                        value: NumberFormat('#,##0.##').format(totalUnits),
                        label: 'Units on hand',
                        icon: Icons.warehouse_outlined,
                        color: AppColors.accentTeal,
                      ),
                      _InventoryMetric(
                        key: const ValueKey('inventory-metric-low-stock'),
                        value: NumberFormat('#,##0').format(lowStockCount),
                        label: 'Low stock',
                        icon: Icons.warning_amber_rounded,
                        color: AppColors.warning,
                      ),
                      _InventoryMetric(
                        key: const ValueKey('inventory-metric-out-of-stock'),
                        value: NumberFormat('#,##0').format(outOfStockCount),
                        label: 'Out of stock',
                        icon: Icons.remove_shopping_cart_outlined,
                        color: AppColors.error,
                      ),
                    ];
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final metric in overview)
                          SizedBox(
                            width: tileWidth,
                            child: _InventoryMetricTile(metric: metric),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppTokens.space6),
                Text('Products', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppTokens.space3),
                SearchBar(
                  key: const ValueKey('inventory-search'),
                  controller: _searchController,
                  leading: const Icon(Icons.search_rounded),
                  hintText: 'Search by name, brand, model, SKU or barcode',
                  onChanged: (value) =>
                      setState(() => _searchQuery = value.trim()),
                  elevation: const WidgetStatePropertyAll(0),
                  backgroundColor:
                      const WidgetStatePropertyAll(AppColors.surface),
                  side: const WidgetStatePropertyAll(
                    BorderSide(color: AppColors.lightGray),
                  ),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppTokens.radiusMedium),
                    ),
                  ),
                ),
                const SizedBox(height: AppTokens.space3),
                _categorySelector(
                  categories,
                  categoryRows,
                  selectedCategoryId,
                ),
                const SizedBox(height: AppTokens.space2),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _statusChip(
                        'All',
                        _StockFilter.all,
                        const ValueKey('inventory-status-all'),
                      ),
                      const SizedBox(width: AppTokens.space2),
                      _statusChip(
                        'Low stock',
                        _StockFilter.lowStock,
                        const ValueKey('inventory-status-low-stock'),
                      ),
                      const SizedBox(width: AppTokens.space2),
                      _statusChip(
                        'Out of stock',
                        _StockFilter.outOfStock,
                        const ValueKey('inventory-status-out-of-stock'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppTokens.space3),
                Text('${filtered.length} products',
                    style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
          ),
        ),
        if (items.isEmpty)
          SliverToBoxAdapter(
            child: EmptyStateWidget(
              icon: Icons.inventory_2_outlined,
              title: 'No products yet',
              subtitle: 'Add a product to start tracking your inventory.',
              actionLabel: 'Add Product',
              onAction: () => context.push('/products/add'),
            ),
          )
        else if (filtered.isEmpty)
          SliverToBoxAdapter(
            child: EmptyStateWidget(
              icon: Icons.search_off_outlined,
              title: 'No products match these filters',
              actionLabel: 'Clear filters',
              onAction: _clearFilters,
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space4,
              0,
              AppTokens.space4,
              AppTokens.space8,
            ),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: AppTokens.space2),
                  child: _InventoryProductTile(
                    product: filtered[index],
                    currency: currency,
                    category: categoriesById[filtered[index].categoryId],
                  ),
                ),
                childCount: filtered.length,
              ),
            ),
          ),
      ],
    );
  }

  Widget _categorySelector(
    AsyncValue<List<Category>> categories,
    List<Category> categoryRows,
    String? selectedCategoryId,
  ) {
    return categories.when(
      loading: () => const LinearProgressIndicator(
        semanticsLabel: 'Loading inventory categories',
      ),
      error: (error, stack) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => ref.invalidate(productCategoriesProvider),
          icon: const Icon(Icons.refresh),
          label: const Text('Could not load categories. Retry'),
        ),
      ),
      data: (_) => DropdownButtonFormField<String?>(
        key: const ValueKey('inventory-category-filter'),
        value: selectedCategoryId,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Category',
          prefixIcon: Icon(Icons.category_outlined),
          border: OutlineInputBorder(),
        ),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('All categories'),
          ),
          for (final category in categoryRows)
            DropdownMenuItem<String?>(
              value: category.id,
              child: Text(category.name),
            ),
        ],
        onChanged: (value) => setState(() => _categoryId = value),
      ),
    );
  }

  Widget _statusChip(
    String label,
    _StockFilter filter,
    Key key,
  ) {
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: _stockFilter == filter,
      onSelected: (_) => setState(() => _stockFilter = filter),
    );
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _categoryId = null;
      _stockFilter = _StockFilter.all;
    });
  }
}

class _InventoryMetricTile extends StatelessWidget {
  const _InventoryMetricTile({required this.metric});

  final _InventoryMetric metric;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: metric.key,
      constraints: const BoxConstraints(minHeight: 86),
      padding: const EdgeInsets.all(AppTokens.space3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusLarge),
        border: Border.all(color: AppColors.lightGray),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: metric.color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(AppTokens.radiusMedium),
            ),
            child: Icon(metric.icon, size: 20, color: metric.color),
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  metric.value,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: metric.color,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(metric.label,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _StockFilter { all, lowStock, outOfStock }

class _InventoryProductTile extends StatelessWidget {
  const _InventoryProductTile({
    required this.product,
    required this.currency,
    this.category,
  });

  final Product product;
  final String currency;
  final String? category;

  @override
  Widget build(BuildContext context) {
    final outOfStock = product.quantity <= 0;
    final lowStock = !outOfStock && product.quantity <= product.minStock;
    final status = outOfStock
        ? 'Out of Stock'
        : lowStock
            ? 'Low Stock'
            : 'In Stock';
    final statusColor =
        outOfStock || lowStock ? AppColors.error : AppColors.success;
    final price =
        CurrencyFormatter(symbol: currency).format(product.sellingPrice);

    return Card(
      key: ValueKey('inventory-product-${product.id}'),
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => context.push('/products/${product.id}'),
        borderRadius: BorderRadius.circular(AppTokens.radiusLarge),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space3),
          child: Row(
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AppTokens.space1),
                    Text(
                      product.sku?.isNotEmpty == true
                          ? 'SKU: ${product.sku}'
                          : product.barcode?.isNotEmpty == true
                              ? 'Barcode: ${product.barcode}'
                              : 'No SKU or barcode',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (category != null)
                      Text(category!,
                          style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: AppTokens.space2),
                    StatusChip(label: status, color: statusColor),
                  ],
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    NumberFormat('#,##0.##').format(product.quantity),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text('units', style: Theme.of(context).textTheme.bodySmall),
                  Text(price, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
              const SizedBox(width: AppTokens.space1),
              const Icon(Icons.chevron_right, color: AppColors.mediumGray),
            ],
          ),
        ),
      ),
    );
  }
}

class _InventoryMetric {
  const _InventoryMetric({
    required this.key,
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });

  final Key key;
  final String value;
  final String label;
  final IconData icon;
  final Color color;
}
