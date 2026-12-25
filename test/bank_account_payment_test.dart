import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/security/bank_account_vault.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/bank_account_repository.dart';
import 'package:wm_app/services/bank_account_service.dart';
import 'package:wm_app/services/sale_service.dart';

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

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late _MemoryVault vault;
  late BankAccountService bankAccounts;
  late SaleService sales;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    vault = _MemoryVault();
    bankAccounts = BankAccountService(BankAccountRepository(database), vault);
    sales = SaleService(database);
    final now = DateTime.now();
    await database.into(database.products).insert(ProductsCompanion.insert(
          id: 'product-1',
          name: 'Test product',
          purchasePrice: 4,
          sellingPrice: 10,
          quantity: const Value(10),
          createdAt: now,
          updatedAt: now,
        ));
  });

  tearDown(() async => database.close());

  const items = [
    LineItemInput(productId: 'product-1', quantity: 1, unitPrice: 10),
  ];

  test('bank transfer requires a saved account and persists its reference',
      () async {
    final account = await bankAccounts.create(const BankAccountDraft(
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      accountNumber: '1234567890',
    ));

    await expectLater(
      sales.createCashSale(items, PaymentMethod.bank),
      throwsA(isA<ValidationException>()),
    );
    expect(await database.select(database.sales).get(), isEmpty);
    expect(await database.select(database.receipts).get(), isEmpty);
    expect(await database.select(database.stockTransactions).get(), isEmpty);

    final saleId = await sales.createCashSale(
      items,
      PaymentMethod.bank,
      bankAccountId: account.id,
    );
    final sale = await (database.select(database.sales)
          ..where((row) => row.id.equals(saleId)))
        .getSingle();
    expect(sale.bankAccountId, account.id);
    expect(await database.select(database.cashEntries).get(), isEmpty);
  });

  test('a referenced bank account cannot be removed', () async {
    final account = await bankAccounts.create(const BankAccountDraft(
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      accountNumber: '1234567890',
    ));
    final saleId = await sales.createCashSale(
      items,
      PaymentMethod.bank,
      bankAccountId: account.id,
    );
    await sales.voidSale(saleId);
    expect(
      (await (database.select(database.sales)
                ..where((row) => row.id.equals(saleId)))
              .getSingle())
          .bankAccountId,
      account.id,
    );

    await expectLater(
      bankAccounts.remove(account.id),
      throwsA(isA<ValidationException>()),
    );
    expect(vault.values[account.id], '1234567890');
    expect((await bankAccounts.getAll()).single.id, account.id);
  });

  test('restored accounts requiring re-entry cannot be used for a transfer',
      () async {
    final now = DateTime.now();
    await database.into(database.bankAccounts).insert(
          BankAccountsCompanion.insert(
            id: 'restored-account',
            bankName: 'Restored Bank',
            accountHolder: 'Shop Owner',
            maskedIdentifier: '•••• 4321',
            createdAt: now,
            updatedAt: now,
          ),
        );

    await expectLater(
      sales.createCashSale(
        items,
        PaymentMethod.bank,
        bankAccountId: 'restored-account',
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(await database.select(database.sales).get(), isEmpty);
    expect(await database.select(database.receipts).get(), isEmpty);
  });

  test('credit-sale down payment keeps the account on its payment row',
      () async {
    final account = await bankAccounts.create(const BankAccountDraft(
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      accountNumber: '1234567890',
    ));
    await database.into(database.customers).insert(CustomersCompanion.insert(
          id: 'customer-1',
          name: 'Test customer',
          createdAt: DateTime.now(),
        ));

    await sales.createCreditSale(
      items,
      'customer-1',
      5,
      null,
      method: PaymentMethod.bank,
      bankAccountId: account.id,
    );

    expect(
      (await database.select(database.customerPayments).getSingle())
          .bankAccountId,
      account.id,
    );
    expect(await database.select(database.cashEntries).get(), isEmpty);
  });

  test('saved account reference is rejected for a non-bank method', () async {
    final account = await bankAccounts.create(const BankAccountDraft(
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      accountNumber: '1234567890',
    ));

    await expectLater(
      sales.createCashSale(
        items,
        PaymentMethod.cash,
        bankAccountId: account.id,
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(await database.select(database.sales).get(), isEmpty);
    expect(await database.select(database.receipts).get(), isEmpty);
  });
}
