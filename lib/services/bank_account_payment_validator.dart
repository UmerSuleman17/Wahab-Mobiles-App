import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';

Future<void> validateBankAccountForPayment({
  required AppDatabase database,
  required PaymentMethod method,
  required double amount,
  required String? bankAccountId,
}) async {
  if (method != PaymentMethod.bank) {
    if (bankAccountId != null) {
      throw const ValidationException(
        'A saved bank account can only be used for a bank transfer.',
        code: 'BANK_ACCOUNT_METHOD_MISMATCH',
      );
    }
    return;
  }

  if (amount <= 0) {
    if (bankAccountId != null) {
      throw const ValidationException(
        'A bank account can only be attached to a recorded payment.',
        code: 'BANK_ACCOUNT_WITHOUT_PAYMENT',
      );
    }
    return;
  }

  if (bankAccountId == null || bankAccountId.trim().isEmpty) {
    throw const ValidationException(
      'Select a saved bank account for this transfer.',
      code: 'BANK_ACCOUNT_REQUIRED',
    );
  }
  final account = await (database.select(database.bankAccounts)
        ..where((row) => row.id.equals(bankAccountId)))
      .getSingleOrNull();
  if (account == null) {
    throw RecordNotFoundException('Bank account', bankAccountId);
  }
  if (account.requiresReentry) {
    throw const ValidationException(
      'Re-enter this account identifier before using the saved account.',
      code: 'BANK_ACCOUNT_REENTRY_REQUIRED',
    );
  }
}
