import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/core/database/app_database.dart';

class ProductLookupResult {
  const ProductLookupResult({required this.product, this.variant});

  final Product product;
  final ProductVariant? variant;
}

final productLookupProvider =
    FutureProvider.family<ProductLookupResult?, String>(
        (ref, identifier) async {
  final code = identifier.trim();
  if (code.isEmpty) return null;

  final variants = ref.watch(productVariantRepositoryProvider);
  final variant =
      await variants.getByBarcode(code) ?? await variants.getBySku(code);
  final products = ref.watch(productRepositoryProvider);
  if (variant != null) {
    return ProductLookupResult(
      product: await products.getById(variant.productId),
      variant: variant,
    );
  }

  final product =
      await products.getByBarcode(code) ?? await products.getBySku(code);
  return product == null ? null : ProductLookupResult(product: product);
});
