import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/data/repositories/setup_repository.dart';
import 'package:wm_app/services/setup_service.dart';

final setupServiceProvider = Provider<SetupService>((ref) {
  return SetupService(SetupRepository(ref.watch(appDatabaseProvider)));
});
