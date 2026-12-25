import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/core/providers/service_providers.dart';

final supplierPaymentOptionsProvider =
    FutureProvider<List<SupplierPaymentOption>>((ref) async {
  final suppliers = await ref.watch(supplierRepositoryProvider).getAll();
  final service = ref.watch(supplierPaymentServiceProvider);
  return Future.wait(
    suppliers.map((supplier) async => SupplierPaymentOption(
          supplier: supplier,
          outstanding: await service.getSupplierBalance(supplier.id),
        )),
  );
});

class SupplierPaymentOption {
  const SupplierPaymentOption({
    required this.supplier,
    required this.outstanding,
  });

  final Supplier supplier;
  final double outstanding;
}
