import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/repository_providers.dart';

final expenseHistoryProvider = FutureProvider((ref) {
  return ref.watch(expenseRepositoryProvider).getAll();
});
