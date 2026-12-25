import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/models/models.dart';

final saleHistoryProvider = StreamProvider.autoDispose<List<SaleHistoryEntry>>(
  (ref) => ref.watch(saleRepositoryProvider).watchAllWithCustomers(),
);
