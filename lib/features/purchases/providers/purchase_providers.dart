import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/models/models.dart';

final purchaseHistoryProvider =
    StreamProvider.autoDispose<List<PurchaseHistoryEntry>>(
  (ref) => ref.watch(purchaseRepositoryProvider).watchAllWithSuppliers(),
);
