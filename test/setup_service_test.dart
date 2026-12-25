import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/auth_repository.dart';
import 'package:wm_app/data/repositories/setup_repository.dart';
import 'package:wm_app/services/auth_service.dart';
import 'package:wm_app/services/setup_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late SetupService setupService;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    setupService = SetupService(SetupRepository(database));
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> complete({
    String name = ' Wahab Mobiles ',
    String phone = '',
    String email = 'owner@example.com',
    String address = 'Mall Road',
    String currency = 'pkr',
    String openingCash = '5000.00',
    String pin = '1234',
    String confirmPin = '1234',
  }) {
    return setupService.completeSetup(
      businessName: name,
      phone: phone,
      email: email,
      address: address,
      currency: currency,
      openingCash: openingCash,
      pin: pin,
      confirmPin: confirmPin,
    );
  }

  test('initial setup atomically saves business, admin, receipt, and cash',
      () async {
    await complete();

    final business =
        await database.select(database.businessEntries).getSingle();
    final admin = await database.select(database.adminEntries).getSingle();
    final receiptSettings =
        await database.select(database.receiptSettings).getSingle();
    final cashEntries = await database.select(database.cashEntries).get();
    final auditEntries = await database.select(database.auditEntries).get();

    expect(business.name, 'Wahab Mobiles');
    expect(business.phone, isNull);
    expect(business.email, 'owner@example.com');
    expect(business.currency, 'PKR');
    expect(business.openingCash, 5000);
    expect(business.isSetupComplete, isTrue);
    expect(admin.pinHash, startsWith('argon2id\$v=19\$'));
    expect(receiptSettings.showBusinessInfo, isTrue);
    expect(cashEntries, hasLength(1));
    expect(cashEntries.single.type, CashEntryType.openingBalance.index);
    expect(cashEntries.single.amount, 5000);
    expect(cashEntries.single.referenceId, business.id);
    expect(
        auditEntries.map((entry) => entry.entityType),
        containsAll([
          AuditEntityType.business.index,
          AuditEntityType.admin.index,
        ]));
    expect(await AuthService(AuthRepository(database)).login('1234'), isTrue);
  });

  test('zero opening cash does not create a ledger movement', () async {
    await complete(openingCash: '0');

    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(
        (await database.select(database.businessEntries).getSingle())
            .openingCash,
        0);
  });

  test('invalid setup input creates no persistent records', () async {
    final invalidInputs = <Future<void> Function()>[
      () => complete(name: '   '),
      () => complete(currency: 'US Dollars'),
      () => complete(openingCash: 'NaN'),
      () => complete(openingCash: '-1'),
      () => complete(openingCash: 'Infinity'),
      () => complete(pin: '12a4'),
      () => complete(pin: '1234', confirmPin: '4321'),
    ];

    for (final runInvalidInput in invalidInputs) {
      await expectLater(runInvalidInput(), throwsA(isA<ValidationException>()));
    }

    expect(await database.select(database.businessEntries).get(), isEmpty);
    expect(await database.select(database.adminEntries).get(), isEmpty);
    expect(await database.select(database.receiptSettings).get(), isEmpty);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('failure during setup rolls back every earlier write', () async {
    await database.customStatement('''
      CREATE TRIGGER fail_receipt_setting
      BEFORE INSERT ON receipt_settings
      BEGIN
        SELECT RAISE(ABORT, 'injected setup failure');
      END;
    ''');

    await expectLater(complete(), throwsA(anything));

    expect(await database.select(database.businessEntries).get(), isEmpty);
    expect(await database.select(database.adminEntries).get(), isEmpty);
    expect(await database.select(database.receiptSettings).get(), isEmpty);
    expect(await database.select(database.cashEntries).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('setup cannot be submitted twice', () async {
    await complete();

    await expectLater(complete(), throwsA(isA<AppException>()));

    expect(await database.select(database.businessEntries).get(), hasLength(1));
    expect(await database.select(database.adminEntries).get(), hasLength(1));
    expect(await database.select(database.receiptSettings).get(), hasLength(1));
    expect(await database.select(database.cashEntries).get(), hasLength(1));
  });

  test('completed setup and PIN survive database reopen', () async {
    final directory = await Directory.systemTemp.createTemp('wm-setup-test-');
    await database.close();
    var fileDatabase =
        AppDatabase(NativeDatabase(File('${directory.path}/setup.db')));

    try {
      var fileSetupService = SetupService(SetupRepository(fileDatabase));
      await fileSetupService.completeSetup(
        businessName: 'Test Business',
        currency: 'PKR',
        openingCash: '1250',
        pin: '5678',
        confirmPin: '5678',
      );
      await fileDatabase.close();

      fileDatabase =
          AppDatabase(NativeDatabase(File('${directory.path}/setup.db')));
      expect(
          await fileDatabase
              .select(fileDatabase.businessEntries)
              .getSingle()
              .then((row) => row.isSetupComplete),
          isTrue);
      expect(await AuthService(AuthRepository(fileDatabase)).login('5678'),
          isTrue);
    } finally {
      await fileDatabase.close();
      await directory.delete(recursive: true);
      database = AppDatabase(NativeDatabase.memory());
      setupService = SetupService(SetupRepository(database));
    }
  });
}
