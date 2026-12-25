import 'package:drift/drift.dart';

import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';

/// Reads and maintains stock-keeping variants for catalog products.
class ProductVariantRepository {
  ProductVariantRepository(this._db);

  final AppDatabase _db;

  /// Retrieves a variant by its [barcode], ignoring surrounding whitespace and
  /// letter case.
  Future<ProductVariant?> getByBarcode(String barcode) {
    final query = _db.select(_db.productVariants)
      ..where((variant) =>
          variant.barcode.trim().lower().equals(barcode.trim().toLowerCase()));
    return query.getSingleOrNull();
  }

  /// Retrieves a variant by its [sku], ignoring surrounding whitespace and
  /// letter case.
  Future<ProductVariant?> getBySku(String sku) {
    final query = _db.select(_db.productVariants)
      ..where((variant) =>
          variant.sku.trim().lower().equals(sku.trim().toLowerCase()));
    return query.getSingleOrNull();
  }

  Future<List<ProductVariant>> getByProduct(String productId) =>
      (_db.select(_db.productVariants)
            ..where((variant) => variant.productId.equals(productId))
            ..orderBy([
              (variant) => OrderingTerm.desc(variant.isDefault),
              (variant) => OrderingTerm.asc(variant.createdAt),
            ]))
          .get();

  Future<ProductVariant> getById(String variantId) async {
    final variant = await (_db.select(_db.productVariants)
          ..where((row) => row.id.equals(variantId)))
        .getSingleOrNull();
    if (variant == null) {
      throw RecordNotFoundException('Product variant', variantId);
    }
    return variant;
  }

  Future<void> insert(ProductVariantsCompanion variant) async {
    await _db.into(_db.productVariants).insert(variant);
  }

  Future<void> update(
    String variantId,
    ProductVariantsCompanion changes,
  ) async {
    final count = await (_db.update(_db.productVariants)
          ..where((row) => row.id.equals(variantId)))
        .write(changes);
    if (count == 0) {
      throw RecordNotFoundException('Product variant', variantId);
    }
  }

  Future<bool> hasHistory(String variantId) async {
    final stockCount = _db.stockTransactions.id.count();
    final saleCount = _db.saleItems.id.count();
    final purchaseCount = _db.purchaseItems.id.count();
    final counts = await Future.wait([
      (_db.selectOnly(_db.stockTransactions)
            ..addColumns([stockCount])
            ..where(_db.stockTransactions.variantId.equals(variantId)))
          .map((row) => row.read(stockCount) ?? 0)
          .getSingle(),
      (_db.selectOnly(_db.saleItems)
            ..addColumns([saleCount])
            ..where(_db.saleItems.variantId.equals(variantId)))
          .map((row) => row.read(saleCount) ?? 0)
          .getSingle(),
      (_db.selectOnly(_db.purchaseItems)
            ..addColumns([purchaseCount])
            ..where(_db.purchaseItems.variantId.equals(variantId)))
          .map((row) => row.read(purchaseCount) ?? 0)
          .getSingle(),
    ]);
    return counts.any((count) => count > 0);
  }

  Future<void> delete(String variantId) async {
    await (_db.delete(_db.productVariants)
          ..where((row) => row.id.equals(variantId)))
        .go();
  }

  static String defaultId(String productId) => 'default:$productId';

  Future<ProductVariant> ensureDefaultForProduct(Product product) async {
    final existing = await (_db.select(_db.productVariants)
          ..where((variant) =>
              variant.productId.equals(product.id) &
              variant.isDefault.equals(true)))
        .getSingleOrNull();
    if (existing != null) return existing;

    await _db.into(_db.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: defaultId(product.id),
            productId: product.id,
            ram: Value(product.ram),
            storage: Value(product.storage),
            color: Value(product.color),
            sku: Value(product.sku),
            barcode: Value(product.barcode),
            purchasePrice: product.purchasePrice,
            sellingPrice: product.sellingPrice,
            quantity: Value(product.quantity),
            minStock: Value(product.minStock),
            isDefault: const Value(true),
            createdAt: product.createdAt,
            updatedAt: product.updatedAt,
          ),
        );
    return (_db.select(_db.productVariants)
          ..where((variant) =>
              variant.productId.equals(product.id) &
              variant.isDefault.equals(true)))
        .getSingle();
  }

  Future<ProductVariant> resolveForProduct(
    Product product, {
    String? variantId,
  }) async {
    final defaultVariant = await ensureDefaultForProduct(product);
    if (variantId == null) return defaultVariant;

    final variant = await (_db.select(_db.productVariants)
          ..where((row) => row.id.equals(variantId)))
        .getSingleOrNull();
    if (variant == null) {
      throw RecordNotFoundException('Product variant', variantId);
    }
    if (variant.productId != product.id) {
      throw const ValidationException(
        'Product variant does not belong to the selected product',
      );
    }
    return variant;
  }

  Future<void> syncDefaultMetadata(Product product) async {
    final variant = await ensureDefaultForProduct(product);
    await (_db.update(_db.productVariants)
          ..where((row) => row.id.equals(variant.id)))
        .write(ProductVariantsCompanion(
      ram: Value(product.ram),
      storage: Value(product.storage),
      color: Value(product.color),
      sku: Value(product.sku),
      barcode: Value(product.barcode),
      purchasePrice: Value(product.purchasePrice),
      sellingPrice: Value(product.sellingPrice),
      minStock: Value(product.minStock),
      updatedAt: Value(product.updatedAt),
    ));
  }
}
