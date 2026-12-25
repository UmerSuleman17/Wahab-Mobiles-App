import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/bank_account_providers.dart';
import 'package:wm_app/core/security/bank_account_vault.dart';
import 'package:wm_app/data/repositories/bank_account_repository.dart';
import 'package:wm_app/features/settings/presentation/bank_accounts_screen.dart';
import 'package:wm_app/services/bank_account_service.dart';

class _MemoryVault implements BankAccountVault {
  final values = <String, String>{};

  @override
  Future<void> write(String accountId, String accountNumber) async {
    values[accountId] = accountNumber;
  }

  @override
  Future<String?> read(String accountId) async => values[accountId];

  @override
  Future<void> delete(String accountId) async => values.remove(accountId);
}

class _FakeBankAccountService extends BankAccountService {
  _FakeBankAccountService(super.repository, super.vault);

  final accounts = <BankAccount>[];
  BankAccountDraft? lastCreated;

  @override
  Future<List<BankAccount>> getAll() async => List.of(accounts);

  @override
  Future<BankAccount> create(BankAccountDraft draft) async {
    lastCreated = draft;
    final now = DateTime.utc(2026, 10, 27);
    final normalized = draft.accountNumber.replaceAll(RegExp(r'[\s-]'), '');
    final account = BankAccount(
      id: 'bank-${accounts.length + 1}',
      bankName: draft.bankName.trim(),
      accountHolder: draft.accountHolder.trim(),
      maskedIdentifier: '•••• ${normalized.substring(normalized.length - 4)}',
      nickname: draft.nickname,
      branch: draft.branch,
      requiresReentry: false,
      createdAt: now,
      updatedAt: now,
    );
    accounts.add(account);
    return account;
  }

  @override
  Future<void> remove(String id) async {
    accounts.removeWhere((account) => account.id == id);
  }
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
  late _FakeBankAccountService service;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    vault = _MemoryVault();
    service = _FakeBankAccountService(BankAccountRepository(database), vault);
  });

  tearDown(() async => database.close());

  Future<void> openScreen(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        bankAccountServiceProvider.overrideWith((ref) => service),
        bankAccountsProvider.overrideWith((ref) => service.getAll()),
      ],
      child: const MaterialApp(home: BankAccountsScreen()),
    ));
    await _pumpFrames(tester);
  }

  testWidgets('adds an account and shows only masked details', (tester) async {
    await openScreen(tester);
    expect(find.text('No saved bank accounts'), findsOneWidget);
    await tester.tap(find.text('Add account'));
    await _pumpUi(tester);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Example Bank');
    await tester.enterText(fields.at(1), 'Shop Owner');
    await tester.enterText(fields.at(2), '1234 5678 9012');
    await tester.enterText(fields.at(3), 'Primary');
    await tester.enterText(fields.at(4), 'Market Road');
    final accountNumberField = find.descendant(
      of: fields.at(2),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(accountNumberField).obscureText, isTrue);
    await tester.tap(find.text('Save account'));
    await _pumpUi(tester);

    expect(find.text('Primary'), findsOneWidget);
    expect(find.text('•••• 9012'), findsOneWidget);
    expect(find.text('123456789012'), findsNothing);
    expect(service.lastCreated?.accountNumber, '1234 5678 9012');
  });

  testWidgets('requires confirmation before deleting a saved account',
      (tester) async {
    service.accounts.add(BankAccount(
      id: 'bank-existing',
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      maskedIdentifier: '•••• 7890',
      requiresReentry: false,
      createdAt: DateTime.utc(2026, 10, 27),
      updatedAt: DateTime.utc(2026, 10, 27),
    ));
    await openScreen(tester);

    await tester.tap(find.byTooltip('Account actions'));
    await _pumpUi(tester);
    await tester.tap(find.text('Remove').last);
    await _pumpUi(tester);
    expect(find.text('Remove bank account?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _pumpUi(tester);
    expect(service.accounts, hasLength(1));

    await tester.tap(find.byTooltip('Account actions'));
    await _pumpUi(tester);
    await tester.tap(find.text('Remove').last);
    await _pumpUi(tester);
    await tester.tap(find.text('Remove').last);
    await _pumpUi(tester);
    expect(service.accounts, isEmpty);
  });
}

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
