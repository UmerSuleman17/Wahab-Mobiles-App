import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';

final receiptHistoryProvider = StreamProvider.autoDispose<List<Receipt>>(
  (ref) => ref.watch(receiptRepositoryProvider).watchAll(),
);

final receiptDataProvider = FutureProvider.family<ReceiptData?, String>(
  (ref, receiptId) =>
      ref.watch(receiptServiceProvider).getReceiptData(receiptId),
);
