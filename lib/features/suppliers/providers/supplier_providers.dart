import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/services/supplier_service.dart';

final supplierServiceProvider = Provider<SupplierService>(
  (ref) => SupplierService(
    ref.watch(appDatabaseProvider),
    suppliers: ref.watch(supplierRepositoryProvider),
  ),
);

final supplierAccountsProvider = StreamProvider<List<SupplierAccount>>(
  (ref) => ref.watch(supplierRepositoryProvider).watchAccounts(),
);

final supplierRecordProvider = FutureProvider.family((ref, String id) {
  return ref.watch(supplierRepositoryProvider).getById(id);
});

final supplierOverviewProvider = FutureProvider.family((ref, String id) async {
  final supplierRepository = ref.watch(supplierRepositoryProvider);
  final account = await supplierRepository.getAccount(id);
  final purchases =
      await ref.watch(purchaseRepositoryProvider).getBySupplier(id);
  return SupplierOverview(account: account, purchases: purchases);
});

class SupplierOverview {
  const SupplierOverview({required this.account, required this.purchases});

  final SupplierAccount account;
  final List<Purchase> purchases;
}
