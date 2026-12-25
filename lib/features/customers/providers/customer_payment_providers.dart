import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/providers/repository_providers.dart';

final customerPaymentOptionsProvider =
    FutureProvider.family<CustomerPaymentOptions, String>(
        (ref, customerId) async {
  final customer =
      await ref.watch(customerRepositoryProvider).getById(customerId);
  final sales =
      await ref.watch(saleRepositoryProvider).getByCustomer(customerId);
  final openSales = sales
      .where((sale) =>
          !sale.isVoided &&
          sale.saleType == SaleType.credit.index &&
          roundMoney(sale.total - sale.amountReceived) > 0)
      .toList(growable: false);

  return CustomerPaymentOptions(customer: customer, sales: openSales);
});

class CustomerPaymentOptions {
  const CustomerPaymentOptions({required this.customer, required this.sales});

  final Customer customer;
  final List<Sale> sales;

  double get totalOutstanding => roundMoney(
        sales.fold<double>(
          0,
          (total, sale) => total + sale.total - sale.amountReceived,
        ),
      );

  double outstandingFor(Sale sale) =>
      roundMoney(sale.total - sale.amountReceived);
}
