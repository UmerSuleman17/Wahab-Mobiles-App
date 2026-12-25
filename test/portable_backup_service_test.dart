import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/services/portable_backup_service.dart';

const testBackupPassphrase = 'correct horse battery staple';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase source;
  late AppDatabase destination;
  late PortableBackupService sourceService;
  late PortableBackupService destinationService;

  Future<AppDatabase> openDatabase() async {
    final database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    return database;
  }

  setUp(() async {
    source = await openDatabase();
    destination = await openDatabase();
    sourceService = PortableBackupService(source);
    destinationService = PortableBackupService(destination);
  });

  tearDown(() async {
    await source.close();
    await destination.close();
  });

  test('exports the current table and column sets', () async {
    final bytes = await sourceService.exportBackup(
      passphrase: testBackupPassphrase,
    );
    final envelope = await _decodeEncryptedEnvelope(bytes);
    final tables = envelope['tables'] as Map<String, dynamic>;
    final expectedTables =
        source.allTables.map((table) => table.actualTableName).toSet();

    expect(envelope['format'], 'wm_app_backup');
    expect(envelope['formatVersion'], 1);
    expect(envelope['schemaVersion'], source.schemaVersion);
    expect(DateTime.parse(envelope['exportedAtUtc'] as String).isUtc, isTrue);
    expect(tables.keys.toSet(), expectedTables);
    for (final table in source.allTables) {
      final rows = tables[table.actualTableName] as List<dynamic>;
      expect(rows, isEmpty);
      expect(
        table.$columns.map((column) => column.name).toSet(),
        isNotEmpty,
      );
    }
  });

  test('records a value-free audit event after portable backup export',
      () async {
    await sourceService.exportBackup(passphrase: testBackupPassphrase);

    final audit = await source.select(source.auditEntries).getSingle();
    expect(audit.action, AuditAction.backup.index);
    expect(audit.entityType, AuditEntityType.backup.index);
    expect(audit.entityId, 'portable');
    expect(audit.previousValue, isNull);
    expect(audit.newValue, 'Portable backup exported.');
    expect(audit.newValue, isNot(contains(testBackupPassphrase)));
  });

  test('new exports encrypt the portable snapshot', () async {
    await source.into(source.appSettings).insert(
          AppSettingsCompanion.insert(
            key: 'private-note',
            value: 'sensitive-business-data',
          ),
        );
    final bytes = await sourceService.exportBackup(
      passphrase: testBackupPassphrase,
    );
    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;

    expect(envelope['format'], 'wm_app_backup');
    expect(envelope['formatVersion'], 2);
    expect(envelope.keys.toSet(), {
      'format',
      'formatVersion',
      'kdf',
      'salt',
      'nonce',
      'cipherText',
      'mac',
    });
    expect(envelope['cipherText'], isNotEmpty);
    expect(envelope.containsKey('tables'), isFalse);
    expect(utf8.decode(bytes), isNot(contains('sensitive-business-data')));
    final summary = await destinationService.inspectBackup(
      bytes,
      passphrase: testBackupPassphrase,
    );
    expect(summary.isEncrypted, isTrue);
    expect(summary.rowCounts['app_settings'], 1);
  });

  test('requires the passphrase and rejects incorrect or tampered backups',
      () async {
    final bytes = await sourceService.exportBackup(
      passphrase: testBackupPassphrase,
    );
    await expectLater(
      sourceService.inspectBackup(bytes),
      throwsA(isA<BackupPassphraseRequiredException>()),
    );
    await expectLater(
      sourceService.inspectBackup(bytes, passphrase: 'wrong passphrase value'),
      throwsFormatException,
    );

    final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final cipherText = envelope['cipherText'] as String;
    final replacement = cipherText.endsWith('A') ? 'B' : 'A';
    envelope['cipherText'] =
        '${cipherText.substring(0, cipherText.length - 1)}$replacement';
    await expectLater(
      sourceService.inspectBackup(
        Uint8List.fromList(utf8.encode(jsonEncode(envelope))),
        passphrase: testBackupPassphrase,
      ),
      throwsFormatException,
    );
  });

  test('rejects weak backup passphrases', () async {
    await expectLater(
      sourceService.exportBackup(passphrase: 'too short'),
      throwsFormatException,
    );
  });

  test('imports legacy plaintext v1 backups with an explicit warning flag',
      () async {
    final legacyBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode(
          await _decodeEncryptedEnvelope(
            await sourceService.exportBackup(
              passphrase: testBackupPassphrase,
            ),
          ),
        ),
      ),
    );
    final summary = await destinationService.inspectBackup(legacyBytes);

    expect(summary.isEncrypted, isFalse);
  });

  test('records a portable restore in the restored database', () async {
    final bytes = await sourceService.exportBackup(
      passphrase: testBackupPassphrase,
    );
    final summary = await destinationService.inspectBackup(
      bytes,
      passphrase: testBackupPassphrase,
    );

    await destinationService.restoreBackup(summary);

    final audit =
        await destination.select(destination.auditEntries).getSingle();
    expect(audit.action, AuditAction.restore.index);
    expect(audit.entityType, AuditEntityType.backup.index);
    expect(audit.entityId, 'portable');
    expect(audit.newValue, 'Portable backup restored.');
  });

  test('restores business, money, ledger, receipt and audit values', () async {
    final createdAt = DateTime.utc(2026, 10, 15, 12, 30);
    await source.into(source.businessEntries).insert(
          BusinessEntriesCompanion.insert(
            id: 'business-1',
            name: 'Local shop',
            openingCash: const Value(12345.67),
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
    await source.into(source.categories).insert(
          CategoriesCompanion.insert(id: 'category-1', name: 'Stock'),
        );
    await source.into(source.products).insert(
          ProductsCompanion.insert(
            id: 'product-1',
            name: 'Widget',
            productType: const Value('mobile_phone'),
            brand: const Value('Acme'),
            model: const Value('X1'),
            ram: const Value('8 GB'),
            storage: const Value('256 GB'),
            color: const Value('Blue'),
            categoryId: const Value('category-1'),
            purchasePrice: 1.11,
            sellingPrice: 1.23,
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
    await source.into(source.productVariants).insert(
          ProductVariantsCompanion.insert(
            id: 'default:product-1',
            productId: 'product-1',
            ram: const Value('8 GB'),
            storage: const Value('256 GB'),
            color: const Value('Blue'),
            sku: const Value('X1-BLUE'),
            barcode: const Value('111222333'),
            purchasePrice: 1.11,
            sellingPrice: 1.23,
            quantity: const Value(2.5),
            minStock: const Value(3),
            isDefault: const Value(true),
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
    await source.into(source.stockTransactions).insert(
          StockTransactionsCompanion.insert(
            id: 'stock-1',
            productId: 'product-1',
            variantId: const Value('default:product-1'),
            type: 0,
            quantity: 2.5,
            unitPrice: 1.11,
            total: 2.775,
            createdAt: createdAt,
          ),
        );
    await source.into(source.cashEntries).insert(
          CashEntriesCompanion.insert(
            id: 'cash-1',
            type: 0,
            amount: 987.65,
            description: 'Opening float',
            createdAt: createdAt,
          ),
        );
    await source.into(source.sales).insert(
          SalesCompanion.insert(
            id: 'sale-1',
            total: 1.23,
            paymentMethod: 0,
            paymentStatus: 0,
            saleType: 0,
            createdAt: createdAt,
          ),
        );
    await source.into(source.receipts).insert(
          ReceiptsCompanion.insert(
            id: 'receipt-1',
            receiptNumber: 'R-0001',
            transactionId: 'sale-1',
            type: 0,
            total: 1.23,
            createdAt: createdAt,
          ),
        );
    await source.into(source.auditEntries).insert(
          AuditEntriesCompanion.insert(
            id: 'audit-1',
            action: 0,
            entityType: 0,
            entityId: 'product-1',
            newValue: const Value('Widget created'),
            createdAt: createdAt,
          ),
        );
    await destination.into(destination.appSettings).insert(
          AppSettingsCompanion.insert(
              key: 'existing', value: 'keep until restore'),
        );

    final summary = await destinationService.inspectBackup(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
      passphrase: testBackupPassphrase,
    );
    expect(summary.rowCounts['business_entries'], 1);
    expect(summary.rowCounts['stock_transactions'], 1);
    expect(summary.rowCounts['receipts'], 1);
    expect(summary.rowCounts['audit_entries'], 1);

    await destinationService.restoreBackup(summary);

    expect(
        (await destination.select(destination.businessEntries).getSingle())
            .openingCash,
        12345.67);
    expect(
        (await destination.select(destination.stockTransactions).getSingle())
            .total,
        2.775);
    expect(
      (await destination.select(destination.stockTransactions).getSingle())
          .variantId,
      'default:product-1',
    );
    expect(
        (await destination.select(destination.cashEntries).getSingle()).amount,
        987.65);
    expect(
        (await destination.select(destination.receipts).getSingle())
            .receiptNumber,
        'R-0001');
    final restoredAudit = await (destination.select(destination.auditEntries)
          ..where((entry) => entry.entityId.equals('product-1')))
        .getSingle();
    expect(restoredAudit.newValue, 'Widget created');
    final restoredProduct =
        await destination.select(destination.products).getSingle();
    expect(restoredProduct.productType, 'mobile_phone');
    expect(restoredProduct.brand, 'Acme');
    expect(restoredProduct.model, 'X1');
    expect(restoredProduct.ram, '8 GB');
    expect(restoredProduct.storage, '256 GB');
    expect(restoredProduct.color, 'Blue');
    final restoredVariant =
        await destination.select(destination.productVariants).getSingle();
    expect(restoredVariant.id, 'default:product-1');
    expect(restoredVariant.sku, 'X1-BLUE');
    expect(restoredVariant.quantity, 2.5);
    expect(await destination.select(destination.appSettings).get(), isEmpty);
  });

  test('account backups are masked and restored accounts require re-entry',
      () async {
    await source.into(source.bankAccounts).insert(
          BankAccountsCompanion.insert(
            id: 'bank-1',
            bankName: 'Example Bank',
            accountHolder: 'Shop Owner',
            maskedIdentifier: '•••• 4321',
            requiresReentry: const Value(false),
            createdAt: DateTime.utc(2026, 10, 27),
            updatedAt: DateTime.utc(2026, 10, 27),
          ),
        );

    final bytes = await sourceService.exportBackup(
      passphrase: testBackupPassphrase,
    );
    final text = utf8.decode(bytes);
    expect(text, isNot(contains('•••• 4321')));
    expect(text, isNot(contains('1234567890124321')));

    final plaintext = await _decodeEncryptedEnvelope(bytes);
    expect(jsonEncode(plaintext), contains('•••• 4321'));
    final summary = await destinationService.inspectBackup(
      bytes,
      passphrase: testBackupPassphrase,
    );
    await destinationService.restoreBackup(summary);
    final restored =
        await destination.select(destination.bankAccounts).getSingle();

    expect(restored.maskedIdentifier, '•••• 4321');
    expect(restored.requiresReentry, isTrue);
  });

  test('v4 portable backups remain importable without bank accounts', () async {
    final envelope = await _decodeEncryptedEnvelope(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
    );
    envelope['schemaVersion'] = 4;
    final tables = envelope['tables'] as Map<String, dynamic>;
    tables.remove('bank_accounts');
    _removeBankAccountReferences(tables);

    final summary = await destinationService.inspectBackup(
      Uint8List.fromList(utf8.encode(jsonEncode(envelope))),
    );
    expect(summary.rowCounts['bank_accounts'], 0);
    await destinationService.restoreBackup(summary);
    expect(await destination.select(destination.bankAccounts).get(), isEmpty);
  });

  test('v5 portable backups preserve masked accounts and default references',
      () async {
    await source.into(source.bankAccounts).insert(
          BankAccountsCompanion.insert(
            id: 'bank-v5',
            bankName: 'Example Bank',
            accountHolder: 'Shop Owner',
            maskedIdentifier: '•••• 4321',
            requiresReentry: const Value(false),
            createdAt: DateTime.utc(2026, 10, 27),
            updatedAt: DateTime.utc(2026, 10, 27),
          ),
        );
    final envelope = await _decodeEncryptedEnvelope(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
    );
    envelope['schemaVersion'] = 5;
    _removeBankAccountReferences(envelope['tables'] as Map<String, dynamic>);

    final summary = await destinationService.inspectBackup(
      Uint8List.fromList(utf8.encode(jsonEncode(envelope))),
    );
    await destinationService.restoreBackup(summary);

    final account =
        await destination.select(destination.bankAccounts).getSingle();
    expect(account.maskedIdentifier, '•••• 4321');
    expect(account.requiresReentry, isTrue);
  });

  test('portable backup preserves a voided customer collection', () async {
    final createdAt = DateTime.utc(2026, 10, 20, 10);
    await source.into(source.customers).insert(
          CustomersCompanion.insert(
            id: 'customer-1',
            name: 'Customer One',
            createdAt: createdAt,
          ),
        );
    await source.into(source.sales).insert(
          SalesCompanion.insert(
            id: 'sale-1',
            customerId: const Value('customer-1'),
            total: 10,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            saleType: SaleType.credit.index,
            createdAt: createdAt,
          ),
        );
    await source.into(source.customerPayments).insert(
          CustomerPaymentsCompanion.insert(
            id: 'payment-1',
            customerId: 'customer-1',
            saleId: const Value('sale-1'),
            amount: 4.5,
            paymentMethod: PaymentMethod.bank.index,
            isVoided: const Value(true),
            createdAt: createdAt,
          ),
        );
    await source.into(source.receipts).insert(
          ReceiptsCompanion.insert(
            id: 'collection-receipt-1',
            receiptNumber: 'CP-20261020-0001',
            transactionId: 'payment-1',
            type: ReceiptType.customerPayment.index,
            total: 4.5,
            createdAt: createdAt,
          ),
        );

    final summary = await destinationService.inspectBackup(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
      passphrase: testBackupPassphrase,
    );
    expect(summary.rowCounts['customer_payments'], 1);
    expect(summary.rowCounts['receipts'], 1);
    await destinationService.restoreBackup(summary);

    final restoredPayment =
        await destination.select(destination.customerPayments).getSingle();
    final restoredReceipt =
        await destination.select(destination.receipts).getSingle();
    expect(restoredPayment.isVoided, isTrue);
    expect(restoredPayment.amount, 4.5);
    expect(restoredReceipt.transactionId, 'payment-1');
    expect(restoredReceipt.type, ReceiptType.customerPayment.index);
  });

  test('rejects malformed, unsupported, and structurally invalid backups',
      () async {
    await expectLater(
      sourceService.inspectBackup(Uint8List.fromList([0xff])),
      throwsFormatException,
    );
    await expectLater(
      sourceService.inspectBackup(Uint8List.fromList(utf8.encode('{'))),
      throwsFormatException,
    );

    final valid = await _decodeEncryptedEnvelope(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
    );
    final wrongFormat = Map<String, dynamic>.from(valid)..['format'] = 'other';
    final futureFormat = Map<String, dynamic>.from(valid)
      ..['formatVersion'] = 3;
    final futureSchema = Map<String, dynamic>.from(valid)
      ..['schemaVersion'] = source.schemaVersion + 1;
    final missingTable = Map<String, dynamic>.from(valid)
      ..['tables'] = Map<String, dynamic>.from(valid['tables'] as Map)
      ..remove('not_used');
    (missingTable['tables'] as Map<String, dynamic>).remove('products');
    final extraColumn = Map<String, dynamic>.from(valid)
      ..['tables'] = Map<String, dynamic>.from(valid['tables'] as Map);
    (extraColumn['tables'] as Map<String, dynamic>)['app_settings'] = [
      {'key': 'x', 'value': 'y', 'extra': 1},
    ];
    final missingColumn = Map<String, dynamic>.from(valid)
      ..['tables'] = Map<String, dynamic>.from(valid['tables'] as Map);
    (missingColumn['tables'] as Map<String, dynamic>)['app_settings'] = [
      {'key': 'x'},
    ];
    final invalidScalar = Map<String, dynamic>.from(valid)
      ..['tables'] = Map<String, dynamic>.from(valid['tables'] as Map);
    (invalidScalar['tables'] as Map<String, dynamic>)['app_settings'] = [
      {
        'key': 'x',
        'value': ['nested']
      },
    ];

    Uint8List encode(Map<String, dynamic> value) =>
        Uint8List.fromList(utf8.encode(jsonEncode(value)));
    for (final envelope in [
      wrongFormat,
      futureFormat,
      futureSchema,
      missingTable,
      extraColumn,
      missingColumn,
      invalidScalar,
    ]) {
      await expectLater(
        sourceService.inspectBackup(encode(envelope)),
        throwsFormatException,
      );
    }
  });

  test('rolls back when rows contain duplicate primary keys', () async {
    await destination.into(destination.appSettings).insert(
          AppSettingsCompanion.insert(key: 'active', value: 'preserved'),
        );

    final decoded = await _decodeEncryptedEnvelope(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
    );
    final tables = decoded['tables'] as Map<String, dynamic>;
    tables['app_settings'] = [
      {'key': 'duplicate', 'value': 'first'},
      {'key': 'duplicate', 'value': 'second'},
    ];
    final invalid = Uint8List.fromList(utf8.encode(jsonEncode(decoded)));
    final summary = await destinationService.inspectBackup(invalid);

    await expectLater(
        destinationService.restoreBackup(summary), throwsA(anything));

    expect(
        (await destination.select(destination.appSettings).getSingle()).value,
        'preserved');
  });

  test('rolls back all changes when restore violates a foreign key', () async {
    await destination.into(destination.appSettings).insert(
          AppSettingsCompanion.insert(key: 'active', value: 'preserved'),
        );
    await destination.into(destination.categories).insert(
          CategoriesCompanion.insert(id: 'old-category', name: 'Old'),
        );
    await source.into(source.categories).insert(
          CategoriesCompanion.insert(id: 'new-category', name: 'New'),
        );
    final createdAt = DateTime.utc(2026, 10, 15);
    await source.into(source.products).insert(
          ProductsCompanion.insert(
            id: 'product-1',
            name: 'Widget',
            categoryId: const Value('new-category'),
            purchasePrice: 1,
            sellingPrice: 2,
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );

    final decoded = await _decodeEncryptedEnvelope(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
    );
    final tables = decoded['tables'] as Map<String, dynamic>;
    final product = Map<String, dynamic>.from(
      (tables['products'] as List<dynamic>).single as Map,
    )..['category_id'] = 'missing-category';
    tables['products'] = [product];
    final invalid = Uint8List.fromList(utf8.encode(jsonEncode(decoded)));
    final summary = await destinationService.inspectBackup(invalid);

    await expectLater(
      destinationService.restoreBackup(summary),
      throwsA(anything),
    );

    expect(
        (await destination.select(destination.appSettings).getSingle()).value,
        'preserved');
    expect((await destination.select(destination.categories).getSingle()).id,
        'old-category');
    expect(await destination.select(destination.products).get(), isEmpty);
  });

  test('rolls back restore when its audit event cannot be written', () async {
    await destination.into(destination.appSettings).insert(
          AppSettingsCompanion.insert(key: 'active', value: 'preserved'),
        );
    await source.into(source.appSettings).insert(
          AppSettingsCompanion.insert(key: 'active', value: 'restored'),
        );
    await destination.customStatement('''
      CREATE TRIGGER reject_portable_restore_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.action = ${AuditAction.restore.index}
        AND NEW.entity_type = ${AuditEntityType.backup.index}
      BEGIN SELECT RAISE(ABORT, 'audit unavailable'); END
    ''');
    final summary = await destinationService.inspectBackup(
      await sourceService.exportBackup(passphrase: testBackupPassphrase),
      passphrase: testBackupPassphrase,
    );

    await expectLater(
      destinationService.restoreBackup(summary),
      throwsA(anything),
    );

    expect(
      (await destination.select(destination.appSettings).getSingle()).value,
      'preserved',
    );
    expect(await destination.select(destination.auditEntries).get(), isEmpty);
  });
}

void _removeBankAccountReferences(Map<String, dynamic> tables) {
  for (final tableName in [
    'sales',
    'purchases',
    'customer_payments',
    'supplier_payments',
    'expenses',
  ]) {
    final rows = tables[tableName] as List<dynamic>;
    for (final row in rows) {
      (row as Map<String, dynamic>).remove('bank_account_id');
    }
  }
}

Future<Map<String, dynamic>> _decodeEncryptedEnvelope(Uint8List bytes) async {
  final outer = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  final salt = base64Url.decode(base64Url.normalize(outer['salt'] as String));
  final key = await Argon2id(
    memory: 19456,
    parallelism: 1,
    iterations: 2,
    hashLength: 32,
  ).deriveKeyFromPassword(password: testBackupPassphrase, nonce: salt);
  final plaintext = await AesGcm.with256bits().decrypt(
    SecretBox(
      base64Url.decode(base64Url.normalize(outer['cipherText'] as String)),
      nonce: base64Url.decode(base64Url.normalize(outer['nonce'] as String)),
      mac: Mac(base64Url.decode(base64Url.normalize(outer['mac'] as String))),
    ),
    secretKey: key,
    aad: utf8.encode('wm_app_backup:2'),
  );
  return jsonDecode(utf8.decode(plaintext)) as Map<String, dynamic>;
}
