import 'package:drift/drift.dart';

import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/product_repository.dart';
import 'package:wm_app/data/repositories/product_variant_repository.dart';

/// Validates and persists catalog variant changes without bypassing the ledger.
class ProductVariantService {
  ProductVariantService(
    this._db, {
    ProductRepository? products,
    ProductVariantRepository? variants,
  })  : _products = products ?? ProductRepository(_db),
        _variants = variants ?? ProductVariantRepository(_db);

  final AppDatabase _db;
  final ProductRepository _products;
  final ProductVariantRepository _variants;
  late final _ledger = Ledger(_db);

  Future<List<ProductVariant>> getByProduct(String productId) async {
    final product = await _products.getById(productId);
    final rows = await _variants.getByProduct(productId);
    if (rows.any((row) => row.isDefault)) return rows;
    await _db.transaction(() => _variants.ensureDefaultForProduct(product));
    return _variants.getByProduct(productId);
  }

  /// Creates a zero-stock variant and records any opening quantity through the
  /// stock ledger in the same transaction.
  Future<String> create({
    required String productId,
    required ProductVariantInput input,
    double openingQuantity = 0,
  }) async {
    _validate(input, openingQuantity: openingQuantity, requireIdentity: true);
    final normalized = _normalize(input);

    return _db.transaction(() async {
      final product = await _products.getById(productId);
      await _variants.ensureDefaultForProduct(product);
      await _ensureCodesAvailable(
        productId: productId,
        input: normalized,
      );

      final now = DateTime.now();
      final id = IdGenerator.generate();
      await _variants.insert(_insertCompanion(
        id: id,
        productId: productId,
        input: normalized,
        createdAt: now,
        updatedAt: now,
      ));

      if (openingQuantity > 0) {
        await _ledger.moveStock(
          productId: productId,
          variantId: id,
          delta: openingQuantity,
          type: StockTransactionType.adjustment,
          unitPrice: normalized.purchasePrice,
          reason: 'Opening stock for variant',
          at: now,
        );
      }
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.product,
        entityId: productId,
        newValue: 'Added variant ${_description(
          id,
          ram: normalized.ram,
          storage: normalized.storage,
          color: normalized.color,
          sku: normalized.sku,
          barcode: normalized.barcode,
        )}',
      );
      return id;
    });
  }

  /// Updates variant metadata and prices. Quantity can only change through the
  /// inventory ledger.
  Future<void> update({
    required String productId,
    required String variantId,
    required ProductVariantInput input,
  }) async {
    _validate(input);
    final normalized = _normalize(input);

    await _db.transaction(() async {
      final product = await _products.getById(productId);
      final current = await _variants.resolveForProduct(
        product,
        variantId: variantId,
      );
      if (!current.isDefault) {
        _validate(input, requireIdentity: true);
      }
      if (await _variants.hasHistory(current.id) &&
          _identityChanged(current, normalized)) {
        throw const ValidationException(
          'Variant identity cannot change after stock or transaction history exists',
        );
      }
      await _ensureCodesAvailable(
        productId: productId,
        variantId: current.id,
        input: normalized,
      );

      final oldDescription = _description(
        current.id,
        ram: current.ram,
        storage: current.storage,
        color: current.color,
        sku: current.sku,
        barcode: current.barcode,
      );
      final changes = _updateCompanion(normalized, DateTime.now());
      if (current.isDefault) {
        await _products.update(
          productId,
          ProductsCompanion(
            ram: Value(normalized.ram),
            storage: Value(normalized.storage),
            color: Value(normalized.color),
            sku: Value(normalized.sku),
            barcode: Value(normalized.barcode),
            purchasePrice: Value(normalized.purchasePrice),
            sellingPrice: Value(normalized.sellingPrice),
            minStock: Value(normalized.minStock),
            updatedAt: Value(DateTime.now()),
          ),
        );
      } else {
        await _variants.update(current.id, changes);
      }
      await _ledger.audit(
        action: AuditAction.update,
        entityType: AuditEntityType.product,
        entityId: productId,
        previousValue: oldDescription,
        newValue: _description(
          current.id,
          ram: normalized.ram,
          storage: normalized.storage,
          color: normalized.color,
          sku: normalized.sku,
          barcode: normalized.barcode,
        ),
      );
    });
  }

  /// Deletes only a non-default variant that has never held stock or appeared
  /// in stock, sale, or purchase history.
  Future<void> remove({
    required String productId,
    required String variantId,
  }) async {
    await _db.transaction(() async {
      await _products.getById(productId);
      final variant = await _variants.getById(variantId);
      if (variant.productId != productId) {
        throw const ValidationException(
          'Product variant does not belong to the selected product',
        );
      }
      if (variant.isDefault) {
        throw const ValidationException(
            'The default variant cannot be removed');
      }
      if (variant.quantity != 0 || await _variants.hasHistory(variantId)) {
        throw const ValidationException(
          'A variant with stock or transaction history cannot be removed',
        );
      }

      await _ledger.audit(
        action: AuditAction.delete,
        entityType: AuditEntityType.product,
        entityId: productId,
        previousValue: 'Removed unused variant ${_description(
          variant.id,
          ram: variant.ram,
          storage: variant.storage,
          color: variant.color,
          sku: variant.sku,
          barcode: variant.barcode,
        )}',
      );
      await _variants.delete(variantId);
    });
  }

  void _validate(
    ProductVariantInput input, {
    double openingQuantity = 0,
    bool requireIdentity = false,
  }) {
    if (!input.purchasePrice.isFinite || input.purchasePrice < 0) {
      throw const ValidationException(
        'Purchase price must be finite and zero or greater',
      );
    }
    if (!input.sellingPrice.isFinite || input.sellingPrice < 0) {
      throw const ValidationException(
        'Selling price must be finite and zero or greater',
      );
    }
    if (input.minStock < 0) {
      throw const ValidationException('Minimum stock must be zero or greater');
    }
    if (!openingQuantity.isFinite || openingQuantity < 0) {
      throw const ValidationException(
        'Opening quantity must be finite and zero or greater',
      );
    }
    if (requireIdentity &&
        [input.ram, input.storage, input.color, input.sku, input.barcode]
            .every((value) => value == null || value.trim().isEmpty)) {
      throw const ValidationException(
        'Add a variant specification, SKU, or barcode to identify this variant',
      );
    }
  }

  ProductVariantInput _normalize(ProductVariantInput input) =>
      ProductVariantInput(
        ram: _optional(input.ram),
        storage: _optional(input.storage),
        color: _optional(input.color),
        sku: _optional(input.sku),
        barcode: _optional(input.barcode),
        purchasePrice: input.purchasePrice,
        sellingPrice: input.sellingPrice,
        minStock: input.minStock,
      );

  bool _identityChanged(ProductVariant current, ProductVariantInput input) =>
      _optional(current.ram) != input.ram ||
      _optional(current.storage) != input.storage ||
      _optional(current.color) != input.color ||
      _optional(current.sku) != input.sku ||
      _optional(current.barcode) != input.barcode;

  String? _optional(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  ProductVariantsCompanion _insertCompanion({
    required String id,
    required String productId,
    required ProductVariantInput input,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) =>
      ProductVariantsCompanion.insert(
        id: id,
        productId: productId,
        ram: Value(input.ram),
        storage: Value(input.storage),
        color: Value(input.color),
        sku: Value(input.sku),
        barcode: Value(input.barcode),
        purchasePrice: input.purchasePrice,
        sellingPrice: input.sellingPrice,
        quantity: const Value(0),
        minStock: Value(input.minStock),
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  ProductVariantsCompanion _updateCompanion(
    ProductVariantInput input,
    DateTime updatedAt,
  ) =>
      ProductVariantsCompanion(
        ram: Value(input.ram),
        storage: Value(input.storage),
        color: Value(input.color),
        sku: Value(input.sku),
        barcode: Value(input.barcode),
        purchasePrice: Value(input.purchasePrice),
        sellingPrice: Value(input.sellingPrice),
        minStock: Value(input.minStock),
        updatedAt: Value(updatedAt),
      );

  Future<void> _ensureCodesAvailable({
    required String productId,
    String? variantId,
    required ProductVariantInput input,
  }) async {
    for (final entry in <(String, String?)>[
      ('sku', input.sku),
      ('barcode', input.barcode),
    ]) {
      final (column, value) = entry;
      if (value == null) continue;
      final normalized = value.toLowerCase();
      final productMatch = await _db.customSelect(
        'SELECT id FROM products WHERE lower(trim($column)) = ? AND id <> ? LIMIT 1',
        variables: [
          Variable.withString(normalized),
          Variable.withString(productId)
        ],
      ).getSingleOrNull();
      if (productMatch != null) {
        throw DuplicateRecordException(column, value);
      }

      final statement = StringBuffer(
        'SELECT id FROM product_variants WHERE lower(trim($column)) = ? ',
      );
      final variables = <Variable<Object>>[Variable.withString(normalized)];
      if (variantId != null) {
        statement.write('AND id <> ? ');
        variables.add(Variable.withString(variantId));
      }
      statement.write('LIMIT 1');
      final variantMatch = await _db
          .customSelect(statement.toString(), variables: variables)
          .getSingleOrNull();
      if (variantMatch != null) {
        throw DuplicateRecordException(column, value);
      }
    }
  }

  String _description(
    String id, {
    String? ram,
    String? storage,
    String? color,
    String? sku,
    String? barcode,
  }) {
    final values = <String?>[
      ram,
      storage,
      color,
      sku,
      barcode,
    ].whereType<String>().where((value) => value.trim().isNotEmpty).toList();
    if (values.isEmpty) return 'ID: $id';
    return 'ID: $id, ${values.join(', ')}';
  }
}
