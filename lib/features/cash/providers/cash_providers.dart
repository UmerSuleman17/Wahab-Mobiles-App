import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';

final dailyCashSummaryProvider =
    FutureProvider.family<DailyCashSummary, DateTime>(
  (ref, date) => ref.watch(cashServiceProvider).getDailyCashSummary(date),
);
