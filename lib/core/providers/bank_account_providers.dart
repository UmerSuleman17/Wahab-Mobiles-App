import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/core/security/bank_account_vault.dart';
import 'package:wm_app/data/repositories/bank_account_repository.dart';
import 'package:wm_app/services/bank_account_service.dart';

final bankAccountVaultProvider = Provider<BankAccountVault>(
  (ref) => FlutterSecureBankAccountVault(),
);

final bankAccountRepositoryProvider = Provider<BankAccountRepository>(
  (ref) => BankAccountRepository(ref.watch(appDatabaseProvider)),
);

final bankAccountServiceProvider = Provider<BankAccountService>(
  (ref) => BankAccountService(
    ref.watch(bankAccountRepositoryProvider),
    ref.watch(bankAccountVaultProvider),
  ),
);

final bankAccountsProvider = FutureProvider<List<BankAccount>>(
  (ref) => ref.watch(bankAccountServiceProvider).getAll(),
);
