import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/service_providers.dart';

final productListProvider = FutureProvider<List<Product>>(
  (ref) => ref.watch(productRepositoryProvider).getAllProducts(),
);

final productCategoriesProvider = FutureProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).getAll(),
);

final businessCurrencyProvider = FutureProvider<String>((ref) async {
  final business = await ref.watch(businessRepositoryProvider).getBusiness();
  return business?.currency ?? 'PKR';
});

final productSuppliersProvider = FutureProvider<List<Supplier>>(
  (ref) => ref.watch(supplierRepositoryProvider).getAll(),
);

final productCategoryProvider = FutureProvider.family<Category, String>(
  (ref, id) => ref.watch(categoryRepositoryProvider).getById(id),
);

final productSupplierProvider = FutureProvider.family<Supplier?, String>(
  (ref, id) => ref.watch(supplierRepositoryProvider).findById(id),
);

final productByIdProvider = FutureProvider.family<Product, String>(
  (ref, id) => ref.watch(productRepositoryProvider).getById(id),
);

final productStockHistoryProvider =
    FutureProvider.family<List<StockTransaction>, String>(
  (ref, id) => ref.watch(inventoryRepositoryProvider).getProductHistory(id),
);

final productVariantsProvider =
    FutureProvider.family<List<ProductVariant>, String>(
  (ref, id) => ref.watch(productVariantServiceProvider).getByProduct(id),
);
