import 'package:drift/drift.dart';

import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/product_repository.dart';
import 'package:wm_app/data/repositories/product_variant_repository.dart';

/// Applies product rules and keeps stock changes in the inventory ledger.
class ProductService {
  ProductService(this._db, {ProductRepository? products})
      : _products = products ?? ProductRepository(_db);

  final AppDatabase _db;
  final ProductRepository _products;
  late final _ledger = Ledger(_db);
  late final _variants = ProductVariantRepository(_db);

  Future<void> create(ProductsCompanion product) async {
    final openingQuantity =
        product.quantity.present ? product.quantity.value : 0.0;
    _validateQuantity(openingQuantity);
    final purchasePrice = product.purchasePrice.value;

    await _db.transaction(() async {
      await _products.create(
        product.copyWith(quantity: const Value(0)),
      );
      final created = await _products.getById(product.id.value);
      var quantity = created.quantity;
      if (openingQuantity > 0) {
        final updated = await _ledger.moveStock(
          productId: created.id,
          delta: openingQuantity,
          type: StockTransactionType.adjustment,
          unitPrice: purchasePrice,
          reason: 'Opening stock',
        );
        quantity = updated.quantity;
      }
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.product,
        entityId: created.id,
        previousValue: 'Quantity: 0',
        newValue:
            'Product: ${created.name}, Quantity: $quantity${openingQuantity > 0 ? ', Reason: Opening stock' : ''}',
      );
    });
  }

  Future<void> update(String id, ProductsCompanion changes) async {
    await _db.transaction(() async {
      final current = await _products.getById(id);
      final targetQuantity =
          changes.quantity.present ? changes.quantity.value : current.quantity;
      _validateQuantity(targetQuantity);

      final defaultVariantId = ProductVariantRepository.defaultId(id);
      if (_changesDefaultVariantIdentity(changes, current) &&
          await _variants.hasHistory(defaultVariantId)) {
        throw const ValidationException(
          'Variant identity cannot change after stock or transaction history exists',
        );
      }

      final productChanges = changes.copyWith(quantity: const Value.absent());
      if (productChanges.toColumns(true).isNotEmpty) {
        await _products.update(id, productChanges);
        final updated = await _products.getById(id);
        final changedFields = _changedMetadataFields(current, updated);
        if (changedFields.isNotEmpty) {
          await _ledger.audit(
            action: AuditAction.update,
            entityType: AuditEntityType.product,
            entityId: id,
            previousValue: 'Product metadata',
            newValue: 'Changed fields: ${changedFields.join(', ')}',
          );
        }
      }
      final delta = targetQuantity - current.quantity;
      if (delta != 0) {
        final updated = await _ledger.moveStock(
          productId: id,
          delta: delta,
          type: StockTransactionType.adjustment,
          unitPrice: current.purchasePrice,
          reason: 'Product quantity update',
        );
        await _ledger.audit(
          action: AuditAction.adjust,
          entityType: AuditEntityType.product,
          entityId: id,
          previousValue: 'Quantity: ${current.quantity}',
          newValue: 'Quantity: ${updated.quantity}, Reason: Product update',
        );
      }
    });
  }

  List<String> _changedMetadataFields(Product before, Product after) => [
        if (before.name != after.name) 'Name',
        if (before.productType != after.productType) 'Product type',
        if (before.brand != after.brand) 'Brand',
        if (before.model != after.model) 'Model',
        if (before.ram != after.ram) 'RAM',
        if (before.storage != after.storage) 'Storage',
        if (before.color != after.color) 'Color',
        if (before.sku != after.sku) 'SKU',
        if (before.barcode != after.barcode) 'Barcode',
        if (before.categoryId != after.categoryId) 'Category',
        if (before.purchasePrice != after.purchasePrice) 'Purchase price',
        if (before.sellingPrice != after.sellingPrice) 'Selling price',
        if (before.minStock != after.minStock) 'Minimum stock',
        if (before.supplierId != after.supplierId) 'Supplier',
        if (before.imagePath != after.imagePath) 'Image',
        if (before.notes != after.notes) 'Notes',
      ];

  bool _changesDefaultVariantIdentity(
    ProductsCompanion changes,
    Product current,
  ) {
    bool changed(Value<String?> field, String? existing) {
      if (!field.present) return false;
      final next = _optional(field.value);
      return next != _optional(existing);
    }

    return changed(changes.ram, current.ram) ||
        changed(changes.storage, current.storage) ||
        changed(changes.color, current.color) ||
        changed(changes.sku, current.sku) ||
        changed(changes.barcode, current.barcode);
  }

  String? _optional(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  void _validateQuantity(double quantity) {
    if (!quantity.isFinite || quantity < 0) {
      throw const ValidationException(
        'Product quantity must be finite and zero or greater',
      );
    }
  }
}
