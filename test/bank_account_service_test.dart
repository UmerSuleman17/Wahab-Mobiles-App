import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/security/bank_account_vault.dart';
import 'package:wm_app/data/repositories/bank_account_repository.dart';
import 'package:wm_app/services/bank_account_service.dart';

class _MemoryVault implements BankAccountVault {
  final values = <String, String>{};
  bool failWrites = false;

  @override
  Future<void> write(String accountId, String accountNumber) async {
    if (failWrites) throw StateError('secure storage unavailable');
    values[accountId] = accountNumber;
  }

  @override
  Future<String?> read(String accountId) async => values[accountId];

  @override
  Future<void> delete(String accountId) async => values.remove(accountId);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late _MemoryVault vault;
  late BankAccountService service;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    vault = _MemoryVault();
    service = BankAccountService(BankAccountRepository(database), vault);
  });

  tearDown(() async => database.close());

  test('stores only a masked identifier in SQLite', () async {
    final account = await service.create(const BankAccountDraft(
      bankName: ' Example Bank ',
      accountHolder: ' Shop Owner ',
      accountNumber: 'pk36 1234-5678 9012 3456 7890',
      nickname: 'Primary',
      branch: 'Market Road',
    ));

    expect(account.bankName, 'Example Bank');
    expect(account.accountHolder, 'Shop Owner');
    expect(account.nickname, 'Primary');
    expect(account.maskedIdentifier, '•••• 7890');
    expect(account.requiresReentry, isFalse);
    expect(vault.values[account.id], 'PK3612345678901234567890');
    final row =
        await database.customSelect('SELECT * FROM bank_accounts').getSingle();
    // The schema intentionally has no raw account-number column.
    expect(row, isNotNull);
    expect(row.data.values, isNot(contains('PK3612345678901234567890')));
    expect(await service.accountNumberForUse(account.id),
        'PK3612345678901234567890');
  });

  test('failed secure write leaves a visible account requiring re-entry',
      () async {
    vault.failWrites = true;

    await expectLater(
      service.create(const BankAccountDraft(
        bankName: 'Example Bank',
        accountHolder: 'Shop Owner',
        accountNumber: '1234567890',
      )),
      throwsA(isA<StateError>()),
    );

    final rows = await service.getAll();
    expect(rows, hasLength(1));
    expect(rows.single.maskedIdentifier, '•••• 7890');
    expect(rows.single.requiresReentry, isTrue);
    await expectLater(
      service.accountNumberForUse(rows.single.id),
      throwsA(isA<ValidationException>()),
    );
  });

  test('missing vault value marks the account for re-entry', () async {
    final account = await service.create(const BankAccountDraft(
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      accountNumber: '1234567890',
    ));
    vault.values.clear();

    await expectLater(
      service.accountNumberForUse(account.id),
      throwsA(isA<ValidationException>()),
    );
    expect((await service.getAll()).single.requiresReentry, isTrue);
  });

  test('invalid account identifiers are rejected before persistence', () async {
    await expectLater(
      service.create(const BankAccountDraft(
        bankName: 'Example Bank',
        accountHolder: 'Shop Owner',
        accountNumber: '12 3!',
      )),
      throwsA(isA<ValidationException>()),
    );
    expect(await service.getAll(), isEmpty);
    expect(vault.values, isEmpty);
  });

  test('removal deletes only the matching secret and metadata row', () async {
    final first = await service.create(const BankAccountDraft(
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      accountNumber: '1234567890',
    ));
    final second = await service.create(const BankAccountDraft(
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      accountNumber: '0987654321',
    ));

    await service.remove(first.id);

    expect(vault.values.keys, [second.id]);
    expect((await service.getAll()).map((account) => account.id), [second.id]);
  });
}
