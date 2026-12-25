import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/services/customer_service.dart';

final customerServiceProvider = Provider<CustomerService>(
  (ref) => CustomerService(
    ref.watch(appDatabaseProvider),
    customers: ref.watch(customerRepositoryProvider),
  ),
);

final customerAccountsProvider = StreamProvider<List<CustomerAccount>>(
  (ref) => ref.watch(customerRepositoryProvider).watchAccounts(),
);

final customerCurrencyProvider = FutureProvider<String>((ref) async =>
    (await ref.watch(businessRepositoryProvider).getBusiness())?.currency ??
    'PKR');

final customerRecordProvider = FutureProvider.family<Customer, String>(
  (ref, id) => ref.watch(customerRepositoryProvider).getById(id),
);

typedef CustomerOverview = ({
  CustomerAccount account,
  List<Sale> sales,
  List<CustomerPayment> payments,
  BusinessEntry? business,
});

final customerOverviewProvider =
    FutureProvider.family<CustomerOverview, String>((ref, customerId) async {
  final customers = ref.watch(customerRepositoryProvider);
  final account = await customers.getAccount(customerId);
  final sales =
      await ref.watch(saleRepositoryProvider).getByCustomer(customerId);
  final payments = await ref
      .watch(customerPaymentRepositoryProvider)
      .getByCustomer(customerId);
  final business = await ref.watch(businessRepositoryProvider).getBusiness();
  return (
    account: account,
    sales: sales,
    payments: payments,
    business: business,
  );
});
