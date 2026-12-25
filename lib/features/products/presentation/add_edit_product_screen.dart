import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' show Value;
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';

class AddEditProductScreen extends ConsumerStatefulWidget {
  final String? productId;
  final String? barcode;
  const AddEditProductScreen({super.key, this.productId, this.barcode});

  @override
  ConsumerState<AddEditProductScreen> createState() =>
      _AddEditProductScreenState();
}

class _AddEditProductScreenState extends ConsumerState<AddEditProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _ramController = TextEditingController();
  final _storageController = TextEditingController();
  final _colorController = TextEditingController();
  final _skuController = TextEditingController();
  late final _barcodeController =
      TextEditingController(text: widget.barcode ?? '');
  final _purchasePriceController = TextEditingController();
  final _sellingPriceController = TextEditingController();
  final _quantityController = TextEditingController(text: '0');
  final _minStockController = TextEditingController(text: '5');
  final _notesController = TextEditingController();
  String? _categoryId;
  String? _supplierId;
  String _productType = ProductType.general.storageValue;
  String? _initializedProductId;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _ramController.dispose();
    _storageController.dispose();
    _colorController.dispose();
    _skuController.dispose();
    _barcodeController.dispose();
    _purchasePriceController.dispose();
    _sellingPriceController.dispose();
    _quantityController.dispose();
    _minStockController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _populate(Product product) {
    if (_initializedProductId == product.id) return;
    _initializedProductId = product.id;
    _nameController.text = product.name;
    _productType = ProductType.fromStorage(product.productType).storageValue;
    _brandController.text = product.brand ?? '';
    _modelController.text = product.model ?? '';
    _ramController.text = product.ram ?? '';
    _storageController.text = product.storage ?? '';
    _colorController.text = product.color ?? '';
    _skuController.text = product.sku ?? '';
    _barcodeController.text = product.barcode ?? '';
    _purchasePriceController.text = product.purchasePrice.toString();
    _sellingPriceController.text = product.sellingPrice.toString();
    _quantityController.text = product.quantity.toString();
    _minStockController.text = product.minStock.toString();
    _notesController.text = product.notes ?? '';
    _categoryId = product.categoryId;
    _supplierId = product.supplierId;
  }

  String? _optionalValue(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String? _validateRequiredText(String? value) =>
      value == null || value.trim().isEmpty ? 'Enter a product name.' : null;

  String? _validatePrice(String? value, String label) {
    final amount = double.tryParse(value?.trim() ?? '');
    if (amount == null || !amount.isFinite || amount < 0) {
      return 'Enter a valid $label price.';
    }
    return null;
  }

  String? _validateQuantity(String? value) {
    final quantity = double.tryParse(value?.trim() ?? '');
    if (quantity == null || !quantity.isFinite || quantity < 0) {
      return 'Enter a valid quantity of zero or more.';
    }
    return null;
  }

  String? _validateMinimumStock(String? value) {
    final quantity = int.tryParse(value?.trim() ?? '');
    if (quantity == null || quantity < 0) {
      return 'Enter a whole minimum-stock value of zero or more.';
    }
    return null;
  }

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    final productId = widget.productId;
    final now = DateTime.now();
    final purchasePrice = double.parse(_purchasePriceController.text.trim());
    final sellingPrice = double.parse(_sellingPriceController.text.trim());
    final quantity = double.parse(_quantityController.text.trim());
    final minStock = int.parse(_minStockController.text.trim());
    final sku = Value(_optionalValue(_skuController.text));
    final barcode = Value(_optionalValue(_barcodeController.text));
    final categoryId = Value(_categoryId);
    final supplierId = Value(_supplierId);
    final notes = Value(_optionalValue(_notesController.text));
    final isMobilePhone = _productType == ProductType.mobilePhone.storageValue;
    final productType = Value(_productType);
    final brand = Value(
      isMobilePhone ? _optionalValue(_brandController.text) : null,
    );
    final model = Value(
      isMobilePhone ? _optionalValue(_modelController.text) : null,
    );
    final ram = Value(
      isMobilePhone ? _optionalValue(_ramController.text) : null,
    );
    final storage = Value(
      isMobilePhone ? _optionalValue(_storageController.text) : null,
    );
    final color = Value(
      isMobilePhone ? _optionalValue(_colorController.text) : null,
    );

    try {
      final service = ref.read(productServiceProvider);
      if (productId == null) {
        await service.create(
          ProductsCompanion.insert(
            id: IdGenerator.generate(),
            name: _nameController.text.trim(),
            productType: productType,
            brand: brand,
            model: model,
            ram: ram,
            storage: storage,
            color: color,
            sku: sku,
            barcode: barcode,
            categoryId: categoryId,
            purchasePrice: purchasePrice,
            sellingPrice: sellingPrice,
            quantity: Value(quantity),
            minStock: Value(minStock),
            supplierId: supplierId,
            notes: notes,
            createdAt: now,
            updatedAt: now,
          ),
        );
      } else {
        await service.update(
          productId,
          ProductsCompanion(
            name: Value(_nameController.text.trim()),
            productType: productType,
            brand: brand,
            model: model,
            ram: ram,
            storage: storage,
            color: color,
            sku: sku,
            barcode: barcode,
            categoryId: categoryId,
            purchasePrice: Value(purchasePrice),
            sellingPrice: Value(sellingPrice),
            quantity: Value(quantity),
            minStock: Value(minStock),
            supplierId: supplierId,
            notes: notes,
            updatedAt: Value(now),
          ),
        );
      }

      if (!mounted) return;
      ref.invalidate(productListProvider);
      if (productId != null) {
        ref.invalidate(productByIdProvider(productId));
        ref.invalidate(productStockHistoryProvider(productId));
      }
      context.pop(true);
    } catch (error) {
      if (!mounted) return;
      final message = error is AppException
          ? error.message
          : 'Could not save product. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.productId != null;
    final product = isEditing
        ? ref.watch(productByIdProvider(widget.productId!))
        : const AsyncValue<Product?>.data(null);
    final categories = ref.watch(productCategoriesProvider);
    final suppliers = ref.watch(productSuppliersProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Product' : 'Add Product'),
      ),
      body: product.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _FormLoadError(
          onRetry: () => ref.invalidate(productByIdProvider(widget.productId!)),
        ),
        data: (existing) {
          if (existing != null) _populate(existing);
          return _buildForm(context, categories, suppliers);
        },
      ),
    );
  }

  Widget _buildForm(
    BuildContext context,
    AsyncValue<List<Category>> categories,
    AsyncValue<List<Supplier>> suppliers,
  ) {
    final isEditing = widget.productId != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const ValueKey('product-name'),
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Product Name *'),
              textCapitalization: TextCapitalization.words,
              validator: _validateRequiredText,
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: const ValueKey('product-type'),
              value: _productType,
              decoration: const InputDecoration(labelText: 'Product Type'),
              items: [
                for (final type in ProductType.values)
                  DropdownMenuItem(
                    value: type.storageValue,
                    child: Text(type.label),
                  ),
              ],
              onChanged: _isSaving
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() => _productType = value);
                    },
            ),
            if (_productType == ProductType.mobilePhone.storageValue) ...[
              const SizedBox(height: 10),
              _mobilePhoneFields(),
            ],
            const SizedBox(height: 10),
            _categoryField(categories),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('product-sku'),
                    controller: _skuController,
                    decoration: const InputDecoration(labelText: 'SKU'),
                    textCapitalization: TextCapitalization.characters,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('add-product-barcode'),
                    controller: _barcodeController,
                    decoration: const InputDecoration(labelText: 'Barcode'),
                    keyboardType: TextInputType.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('product-purchase-price'),
                    controller: _purchasePriceController,
                    decoration:
                        const InputDecoration(labelText: 'Purchase Price *'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (value) => _validatePrice(value, 'purchase'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('product-selling-price'),
                    controller: _sellingPriceController,
                    decoration:
                        const InputDecoration(labelText: 'Selling Price *'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (value) => _validatePrice(value, 'selling'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('product-quantity'),
                    controller: _quantityController,
                    decoration:
                        const InputDecoration(labelText: 'Current Stock'),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: _validateQuantity,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('product-min-stock'),
                    controller: _minStockController,
                    decoration: const InputDecoration(labelText: 'Min Stock'),
                    keyboardType: TextInputType.number,
                    validator: _validateMinimumStock,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _supplierField(suppliers),
            const SizedBox(height: 10),
            TextFormField(
              key: const ValueKey('product-notes'),
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Notes'),
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('save-product'),
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isEditing ? 'Save Changes' : 'Save Product'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryField(AsyncValue<List<Category>> state) => state.when(
        loading: () => const LinearProgressIndicator(),
        error: (error, stack) => _OptionLoadError(
          label: 'Categories could not be loaded.',
          onRetry: () => ref.invalidate(productCategoriesProvider),
        ),
        data: (items) {
          final hasSavedValue = items.any((item) => item.id == _categoryId);
          return DropdownButtonFormField<String>(
            value: _categoryId ?? '',
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Uncategorized')),
              if (_categoryId != null && !hasSavedValue)
                DropdownMenuItem(
                  value: _categoryId,
                  child: const Text('Saved category'),
                ),
              for (final category in items)
                DropdownMenuItem(
                  value: category.id,
                  child: Text(category.name),
                ),
            ],
            onChanged: _isSaving
                ? null
                : (value) => setState(() => _categoryId =
                    value == null || value.isEmpty ? null : value),
          );
        },
      );

  Widget _mobilePhoneFields() => Column(
        children: [
          TextFormField(
            key: const ValueKey('product-brand'),
            controller: _brandController,
            decoration: const InputDecoration(labelText: 'Brand / Company'),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const ValueKey('product-model'),
            controller: _modelController,
            decoration: const InputDecoration(labelText: 'Model'),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const ValueKey('product-ram'),
                  controller: _ramController,
                  decoration: const InputDecoration(labelText: 'RAM'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const ValueKey('product-storage'),
                  controller: _storageController,
                  decoration: const InputDecoration(labelText: 'Storage'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const ValueKey('product-color'),
            controller: _colorController,
            decoration: const InputDecoration(labelText: 'Color'),
            textCapitalization: TextCapitalization.words,
          ),
        ],
      );

  Widget _supplierField(AsyncValue<List<Supplier>> state) => state.when(
        loading: () => const LinearProgressIndicator(),
        error: (error, stack) => _OptionLoadError(
          label: 'Suppliers could not be loaded.',
          onRetry: () => ref.invalidate(productSuppliersProvider),
        ),
        data: (items) {
          final hasSavedValue = items.any((item) => item.id == _supplierId);
          return DropdownButtonFormField<String>(
            value: _supplierId ?? '',
            decoration: const InputDecoration(labelText: 'Supplier'),
            items: [
              const DropdownMenuItem(value: '', child: Text('No supplier')),
              if (_supplierId != null && !hasSavedValue)
                DropdownMenuItem(
                  value: _supplierId,
                  child: const Text('Saved supplier'),
                ),
              for (final supplier in items)
                DropdownMenuItem(
                  value: supplier.id,
                  child: Text(supplier.name),
                ),
            ],
            onChanged: _isSaving
                ? null
                : (value) => setState(() => _supplierId =
                    value == null || value.isEmpty ? null : value),
          );
        },
      );
}

class _OptionLoadError extends StatelessWidget {
  const _OptionLoadError({required this.label, required this.onRetry});
  final String label;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(label)),
          IconButton(onPressed: onRetry, icon: const Icon(Icons.refresh)),
        ],
      );
}

class _FormLoadError extends StatelessWidget {
  const _FormLoadError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load this product.'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
}
