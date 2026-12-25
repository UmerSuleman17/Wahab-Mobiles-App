import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/supplier_repository.dart';
import 'package:wm_app/services/supplier_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late SupplierRepository suppliers;
  late SupplierService service;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    suppliers = SupplierRepository(database);
    service = SupplierService(database, suppliers: suppliers);
  });

  tearDown(() async => database.close());

  test('create trims values and writes a supplier audit entry atomically',
      () async {
    final supplierId = await service.create(
      name: '  Acme Parts  ',
      phone: ' 0300 1234567 ',
      email: ' parts@example.com ',
      address: '  Main Road  ',
      notes: '  Local distributor  ',
    );

    final supplier = await suppliers.getById(supplierId);
    final audits = await (database.select(database.auditEntries)
          ..where((row) => row.entityId.equals(supplierId)))
        .get();

    expect(supplier.name, 'Acme Parts');
    expect(supplier.phone, '0300 1234567');
    expect(supplier.email, 'parts@example.com');
    expect(supplier.address, 'Main Road');
    expect(supplier.notes, 'Local distributor');
    expect(audits, hasLength(1));
    expect(audits.single.action, AuditAction.create.index);
    expect(audits.single.entityType, AuditEntityType.supplier.index);
    expect(audits.single.newValue, contains('Acme Parts'));
  });

  test('rejects a blank supplier name without writing supplier or audit',
      () async {
    await expectLater(
      service.create(name: '   '),
      throwsA(isA<ValidationException>()),
    );

    expect(await suppliers.getAll(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('supplier create rolls back when its audit write fails', () async {
    await database.customStatement('''
      CREATE TRIGGER reject_supplier_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.supplier.index}
      BEGIN SELECT RAISE(ABORT, 'audit unavailable'); END
    ''');

    await expectLater(
      service.create(name: 'Acme Parts'),
      throwsA(anything),
    );

    expect(await suppliers.getAll(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('updates supplier fields and records previous and new names', () async {
    final supplierId = await suppliers.create(name: 'Old Name');

    await service.update(
      supplierId,
      name: ' New Name ',
      email: 'new@example.com',
    );

    final supplier = await suppliers.getById(supplierId);
    final audits = await (database.select(database.auditEntries)
          ..where((row) => row.entityId.equals(supplierId)))
        .get();

    expect(supplier.name, 'New Name');
    expect(supplier.email, 'new@example.com');
    expect(audits, hasLength(1));
    expect(audits.single.action, AuditAction.update.index);
    expect(audits.single.previousValue, contains('Old Name'));
    expect(audits.single.newValue, contains('New Name'));
  });

  test('history-free deletion removes supplier and records the deletion',
      () async {
    final supplierId = await suppliers.create(name: 'Unused supplier');

    await service.delete(supplierId);

    expect(await suppliers.findById(supplierId), isNull);
    final audits = await (database.select(database.auditEntries)
          ..where((row) => row.entityId.equals(supplierId)))
        .get();
    expect(audits, hasLength(1));
    expect(audits.single.action, AuditAction.delete.index);
  });

  test('purchase history prevents supplier deletion and remains intact',
      () async {
    final supplierId = await suppliers.create(name: 'Historic supplier');
    await database.into(database.purchases).insert(
          PurchasesCompanion.insert(
            id: 'purchase-1',
            supplierId: supplierId,
            total: 500,
            paymentMethod: PaymentMethod.cash.index,
            paymentStatus: PaymentStatus.pending.index,
            createdAt: DateTime(2026, 1, 1),
          ),
        );

    await expectLater(
      service.delete(supplierId),
      throwsA(isA<ValidationException>()),
    );

    expect(await suppliers.findById(supplierId), isNotNull);
    expect(await database.select(database.purchases).get(), hasLength(1));
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('supplier payment history prevents supplier deletion', () async {
    final supplierId = await suppliers.create(name: 'Paid supplier');
    await database.into(database.supplierPayments).insert(
          SupplierPaymentsCompanion.insert(
            id: 'payment-1',
            supplierId: supplierId,
            amount: 100,
            paymentMethod: PaymentMethod.cash.index,
            createdAt: DateTime(2026, 1, 1),
          ),
        );

    await expectLater(
      service.delete(supplierId),
      throwsA(isA<ValidationException>()),
    );

    expect(await suppliers.findById(supplierId), isNotNull);
    expect(
        await database.select(database.supplierPayments).get(), hasLength(1));
  });
}
