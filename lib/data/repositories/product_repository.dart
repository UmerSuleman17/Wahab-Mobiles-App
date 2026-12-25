import 'package:drift/drift.dart';

import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/product_variant_repository.dart';

/// Repository for product inventory operations.
///
/// Provides CRUD, search, stock-level queries, and
/// aggregate inventory value calculations.
class ProductRepository {
  ProductRepository(this._db);

  final AppDatabase _db;
  late final _variants = ProductVariantRepository(_db);

  /// Retrieves all products ordered by name.
  Future<List<Product>> getAllProducts() {
    final query = _db.select(_db.products)
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.get();
  }

  /// Retrieves a single product by [id].
  ///
  /// Throws [RecordNotFoundException] if not found.
  Future<Product> getById(String id) async {
    final query = _db.select(_db.products)..where((t) => t.id.equals(id));
    final result = await query.getSingleOrNull();
    if (result == null) {
      throw RecordNotFoundException('Product', id);
    }
    return result;
  }

  /// Retrieves a product by its [barcode], or null if not found.
  Future<Product?> getByBarcode(String barcode) {
    final query = _db.select(_db.products)
      ..where((t) => t.barcode.lower().equals(barcode.trim().toLowerCase()));
    return query.getSingleOrNull();
  }

  /// Retrieves a product by its [sku], or null if not found.
  Future<Product?> getBySku(String sku) {
    final query = _db.select(_db.products)
      ..where((t) => t.sku.lower().equals(sku.trim().toLowerCase()));
    return query.getSingleOrNull();
  }

  /// Searches products by name, brand, model, SKU, or barcode containing [query].
  Future<List<Product>> search(String query) {
    final pattern = '%$query%';
    final q = _db.select(_db.products)
      ..where((t) =>
          t.name.like(pattern) |
          t.brand.like(pattern) |
          t.model.like(pattern) |
          t.sku.like(pattern) |
          t.barcode.like(pattern))
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return q.get();
  }

  /// Retrieves all products in a given [categoryId].
  Future<List<Product>> getByCategory(String categoryId) {
    final query = _db.select(_db.products)
      ..where((t) => t.categoryId.equals(categoryId))
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.get();
  }

  /// Retrieves products whose quantity is at or below their minimum stock level
  /// but still greater than zero.
  Future<List<Product>> getLowStock() {
    final query = _db.select(_db.products)
      ..where((t) =>
          t.quantity.isSmallerOrEqual(t.minStock.cast<double>()) &
          t.quantity.isBiggerThanValue(0))
      ..orderBy([(t) => OrderingTerm.asc(t.quantity)]);
    return query.get();
  }

  /// Retrieves products with zero quantity.
  Future<List<Product>> getOutOfStock() {
    final query = _db.select(_db.products)
      ..where((t) => t.quantity.equals(0))
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.get();
  }

  /// Creates a new product from the given [companion].
  Future<void> create(ProductsCompanion companion) async {
    await _db.transaction(() async {
      _validateCompanion(companion, creating: true);
      final sku = _normalizedCode(companion.sku);
      final barcode = _normalizedCode(companion.barcode);
      if (sku != null) await _ensureCodeAvailable('sku', sku);
      if (barcode != null) await _ensureCodeAvailable('barcode', barcode);
      final quantity =
          companion.quantity.present ? companion.quantity.value : 0;
      if (quantity != 0) {
        throw const ValidationException(
          'Initial stock must be recorded through ProductService',
        );
      }
      await _db.into(_db.products).insert(companion.copyWith(
            name: Value(companion.name.value.trim()),
            productType: Value(_normalizedType(companion.productType)),
            brand: Value(_normalizedOptional(companion.brand)),
            model: Value(_normalizedOptional(companion.model)),
            ram: Value(_normalizedOptional(companion.ram)),
            storage: Value(_normalizedOptional(companion.storage)),
            color: Value(_normalizedOptional(companion.color)),
            sku: Value(sku),
            barcode: Value(barcode),
          ));
      final product = await (_db.select(_db.products)
            ..where((row) => row.id.equals(companion.id.value)))
          .getSingle();
      await _variants.ensureDefaultForProduct(product);
    });
  }

  /// Updates a product identified by [id] with the given [companion].
  ///
  /// Throws [RecordNotFoundException] if the product does not exist.
  Future<void> update(String id, ProductsCompanion companion) async {
    await _db.transaction(() async {
      final existing = await (_db.select(_db.products)
            ..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (existing == null) throw RecordNotFoundException('Product', id);
      _validateCompanion(
        companion,
        creating: false,
        existingType: existing.productType,
      );
      if (companion.quantity.present &&
          companion.quantity.value != existing.quantity) {
        throw const ValidationException(
          'Product quantity changes must be recorded through ProductService',
        );
      }
      final sku = _normalizedCode(companion.sku);
      final barcode = _normalizedCode(companion.barcode);
      if (companion.sku.present && sku != null) {
        await _ensureCodeAvailable('sku', sku, excludingId: id);
      }
      if (companion.barcode.present && barcode != null) {
        await _ensureCodeAvailable('barcode', barcode, excludingId: id);
      }
      final count = await (_db.update(_db.products)
            ..where((t) => t.id.equals(id)))
          .write(companion.copyWith(
        name: companion.name.present
            ? Value(companion.name.value.trim())
            : companion.name,
        productType: companion.productType.present
            ? Value(_normalizedType(companion.productType))
            : companion.productType,
        brand: companion.brand.present
            ? Value(_normalizedOptional(companion.brand))
            : companion.brand,
        model: companion.model.present
            ? Value(_normalizedOptional(companion.model))
            : companion.model,
        ram: companion.ram.present
            ? Value(_normalizedOptional(companion.ram))
            : companion.ram,
        storage: companion.storage.present
            ? Value(_normalizedOptional(companion.storage))
            : companion.storage,
        color: companion.color.present
            ? Value(_normalizedOptional(companion.color))
            : companion.color,
        sku: companion.sku.present ? Value(sku) : companion.sku,
        barcode: companion.barcode.present ? Value(barcode) : companion.barcode,
        updatedAt: companion.updatedAt.present
            ? companion.updatedAt
            : Value(DateTime.now()),
      ));
      if (count == 0) throw RecordNotFoundException('Product', id);
      final updated = await (_db.select(_db.products)
            ..where((row) => row.id.equals(id)))
          .getSingle();
      await _variants.syncDefaultMetadata(updated);
    });
  }

  /// Deletes a product by [id].
  ///
  /// Throws [RecordNotFoundException] if the product does not exist.
  Future<void> delete(String id) async {
    final count =
        await (_db.delete(_db.products)..where((t) => t.id.equals(id))).go();
    if (count == 0) {
      throw RecordNotFoundException('Product', id);
    }
  }

  /// Returns the total number of products.
  Future<int> getCount() async {
    final countExpr = _db.products.id.count();
    final query = _db.selectOnly(_db.products)..addColumns([countExpr]);
    final result = await query.getSingle();
    return result.read(countExpr) ?? 0;
  }

  /// Returns the total inventory value (sum of quantity × purchasePrice).
  Future<double> getTotalInventoryValue() async {
    final valueExpr =
        (_db.products.quantity * _db.products.purchasePrice).sum();
    final query = _db.selectOnly(_db.products)..addColumns([valueExpr]);
    final result = await query.getSingle();
    return result.read(valueExpr) ?? 0.0;
  }

  void _validateCompanion(
    ProductsCompanion companion, {
    required bool creating,
    String existingType = 'general',
  }) {
    if (creating &&
        (!companion.name.present ||
            !companion.purchasePrice.present ||
            !companion.sellingPrice.present)) {
      throw const ValidationException('Product name and prices are required');
    }
    if (companion.name.present && companion.name.value.trim().isEmpty) {
      throw const ValidationException('Product name is required');
    }
    if (companion.productType.present &&
        !ProductType.values.any(
          (type) => type.storageValue == companion.productType.value,
        )) {
      throw const ValidationException('Choose a supported product type');
    }
    final type = companion.productType.present
        ? companion.productType.value
        : existingType;
    if (type == ProductType.general.storageValue &&
        [
          companion.brand,
          companion.model,
          companion.ram,
          companion.storage,
          companion.color,
        ].any((field) =>
            field.present && field.value?.trim().isNotEmpty == true)) {
      throw const ValidationException(
        'Phone specifications require the Mobile Phone product type',
      );
    }
    if (companion.purchasePrice.present &&
        (!companion.purchasePrice.value.isFinite ||
            companion.purchasePrice.value < 0)) {
      throw const ValidationException(
        'Purchase price must be finite and zero or greater',
      );
    }
    if (companion.sellingPrice.present &&
        (!companion.sellingPrice.value.isFinite ||
            companion.sellingPrice.value < 0)) {
      throw const ValidationException(
        'Selling price must be finite and zero or greater',
      );
    }
    if (companion.quantity.present &&
        (!companion.quantity.value.isFinite || companion.quantity.value < 0)) {
      throw const ValidationException(
        'Product quantity must be finite and zero or greater',
      );
    }
    if (companion.minStock.present && companion.minStock.value < 0) {
      throw const ValidationException('Minimum stock must be zero or greater');
    }
  }

  String? _normalizedCode(Value<String?> code) {
    if (!code.present) return null;
    final value = code.value?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  String _normalizedType(Value<String> type) {
    if (!type.present) return ProductType.general.storageValue;
    return type.value;
  }

  String? _normalizedOptional(Value<String?> value) {
    if (!value.present) return null;
    final normalized = value.value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  Future<void> _ensureCodeAvailable(
    String column,
    String value, {
    String? excludingId,
  }) async {
    final statement = StringBuffer(
      'SELECT id FROM products WHERE lower(trim($column)) = ? ',
    );
    final variables = <Variable<Object>>[
      Variable.withString(value.toLowerCase()),
    ];
    if (excludingId != null) {
      statement.write('AND id <> ? ');
      variables.add(Variable.withString(excludingId));
    }
    statement.write('LIMIT 1');
    final duplicate = await _db
        .customSelect(
          statement.toString(),
          variables: variables,
        )
        .getSingleOrNull();
    if (duplicate != null) throw DuplicateRecordException(column, value);

    final variantStatement = StringBuffer(
      'SELECT id FROM product_variants '
      'WHERE lower(trim($column)) = ? ',
    );
    final variantVariables = <Variable<Object>>[
      Variable.withString(value.toLowerCase()),
    ];
    if (excludingId != null) {
      // Product fields mirror their own default variant. Other variants on
      // that same product still need to remain unique.
      variantStatement.write('AND (product_id <> ? OR is_default = 0) ');
      variantVariables.add(Variable.withString(excludingId));
    }
    variantStatement.write('LIMIT 1');
    final duplicateVariant = await _db
        .customSelect(variantStatement.toString(), variables: variantVariables)
        .getSingleOrNull();
    if (duplicateVariant != null) {
      throw DuplicateRecordException(column, value);
    }
  }
}
