import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/models/models.dart';

final transactionFilterProvider =
    StateProvider<TransactionFilter>((ref) => const TransactionFilter());

final transactionHistoryProvider =
    FutureProvider<List<TransactionRecord>>((ref) {
  final filter = ref.watch(transactionFilterProvider);
  return ref.watch(transactionRepositoryProvider).getAll(filter);
});

final transactionRecordProvider =
    FutureProvider.family<TransactionRecord?, String>((ref, id) async {
  final records = await ref
      .watch(transactionRepositoryProvider)
      .getAll(const TransactionFilter());
  for (final record in records) {
    if (record.id == id) return record;
  }
  return null;
});

final saleLineItemsProvider =
    FutureProvider.family<List<LineItemView>, String>((ref, id) async {
  final detail = await ref.watch(saleRepositoryProvider).getSaleDetail(id);
  return detail.items;
});

final purchaseLineItemsProvider =
    FutureProvider.family<List<LineItemView>, String>((ref, id) async {
  final detail =
      await ref.watch(purchaseRepositoryProvider).getPurchaseDetail(id);
  return detail.items;
});
