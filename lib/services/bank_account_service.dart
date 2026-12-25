import 'package:drift/drift.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/security/bank_account_vault.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/data/repositories/bank_account_repository.dart';

class BankAccountDraft {
  const BankAccountDraft({
    required this.bankName,
    required this.accountHolder,
    required this.accountNumber,
    this.nickname,
    this.branch,
  });

  final String bankName;
  final String accountHolder;
  final String accountNumber;
  final String? nickname;
  final String? branch;
}

class BankAccountService {
  BankAccountService(this._accounts, this._vault);

  final BankAccountRepository _accounts;
  final BankAccountVault _vault;

  Future<List<BankAccount>> getAll() => _accounts.getAll();

  Future<BankAccount> create(BankAccountDraft draft) async {
    final details = _normalize(draft);
    final id = IdGenerator.generate();
    final now = DateTime.now();
    await _accounts.create(_metadata(
      id: id,
      details: details,
      createdAt: now,
      requiresReentry: true,
    ));

    // Keep the row unusable until its secure value is durably written.
    await _vault.write(id, details.accountNumber);
    await _accounts.setRequiresReentry(id, false);
    return _accounts.getById(id);
  }

  Future<BankAccount> update(String id, BankAccountDraft draft) async {
    final current = await _accounts.getById(id);
    final details = _normalize(draft);
    final now = DateTime.now();
    await _accounts.updateMetadata(
      id,
      _metadata(
        id: id,
        details: details,
        createdAt: current.createdAt,
        updatedAt: now,
        requiresReentry: true,
      ),
    );
    await _vault.write(id, details.accountNumber);
    await _accounts.setRequiresReentry(id, false);
    return _accounts.getById(id);
  }

  Future<String> accountNumberForUse(String id) async {
    final account = await _accounts.getById(id);
    if (account.requiresReentry) {
      throw const ValidationException(
        'Re-enter this account identifier before using the saved account.',
        code: 'BANK_ACCOUNT_REENTRY_REQUIRED',
      );
    }
    final value = await _vault.read(id);
    if (value == null) {
      await _accounts.setRequiresReentry(id, true);
      throw const ValidationException(
        'The saved account identifier is unavailable. Re-enter it to continue.',
        code: 'BANK_ACCOUNT_REENTRY_REQUIRED',
      );
    }
    return value;
  }

  Future<void> remove(String id) async {
    await _accounts.getById(id);
    if (await _accounts.hasFinancialReferences(id)) {
      throw const ValidationException(
        'This bank account is linked to transaction history and cannot be removed.',
        code: 'BANK_ACCOUNT_IN_USE',
      );
    }
    // If secure storage or the database fails partway through, the metadata
    // remains visible as needing re-entry rather than silently trusting a
    // stale account number.
    await _accounts.setRequiresReentry(id, true);
    await _vault.delete(id);
    await _accounts.delete(id);
  }

  BankAccountsCompanion _metadata({
    required String id,
    required _NormalizedDetails details,
    required DateTime createdAt,
    DateTime? updatedAt,
    required bool requiresReentry,
  }) =>
      BankAccountsCompanion.insert(
        id: id,
        bankName: details.bankName,
        accountHolder: details.accountHolder,
        maskedIdentifier: details.maskedIdentifier,
        nickname: Value(details.nickname),
        branch: Value(details.branch),
        requiresReentry: Value(requiresReentry),
        createdAt: createdAt,
        updatedAt: updatedAt ?? createdAt,
      );

  _NormalizedDetails _normalize(BankAccountDraft draft) {
    final bankName = draft.bankName.trim();
    final accountHolder = draft.accountHolder.trim();
    final accountNumber =
        draft.accountNumber.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (bankName.isEmpty || accountHolder.isEmpty) {
      throw const ValidationException(
        'Bank name and account holder are required.',
        code: 'BANK_ACCOUNT_DETAILS_REQUIRED',
      );
    }
    if (!RegExp(r'^[A-Z0-9]{4,34}$').hasMatch(accountNumber)) {
      throw const ValidationException(
        'Enter an account number or IBAN using 4 to 34 letters or digits.',
        code: 'BANK_ACCOUNT_IDENTIFIER_INVALID',
      );
    }
    return _NormalizedDetails(
      bankName: bankName,
      accountHolder: accountHolder,
      accountNumber: accountNumber,
      maskedIdentifier:
          '•••• ${accountNumber.substring(accountNumber.length - 4)}',
      nickname: _optionalText(draft.nickname),
      branch: _optionalText(draft.branch),
    );
  }

  String? _optionalText(String? value) {
    final normalized = value?.trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }
}

class _NormalizedDetails {
  const _NormalizedDetails({
    required this.bankName,
    required this.accountHolder,
    required this.accountNumber,
    required this.maskedIdentifier,
    required this.nickname,
    required this.branch,
  });

  final String bankName;
  final String accountHolder;
  final String accountNumber;
  final String maskedIdentifier;
  final String? nickname;
  final String? branch;
}
