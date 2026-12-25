import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/services/customer_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late CustomerService customers;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    customers = CustomerService(database);
  });

  tearDown(() => database.close());

  test('creates and updates validated customer details with audit entries',
      () async {
    final id = await customers.create(
      name: '  Ayesha Khan  ',
      phone: '  +92 300 1234567 ',
    );

    var customer = await database.select(database.customers).getSingle();
    expect(customer.id, id);
    expect(customer.name, 'Ayesha Khan');
    expect(customer.phone, '+92 300 1234567');
    expect(await database.select(database.auditEntries).get(), hasLength(1));

    await customers.update(
      id,
      name: 'Ayesha Ali',
      phone: '+92 301 7654321',
      address: 'Market Road',
      notes: 'Regular customer',
    );

    customer = await database.select(database.customers).getSingle();
    final audit = await database.select(database.auditEntries).get();
    expect(customer.name, 'Ayesha Ali');
    expect(customer.phone, '+92 301 7654321');
    expect(customer.address, 'Market Road');
    expect(customer.notes, 'Regular customer');
    expect(audit.map((row) => row.action), [
      AuditAction.create.index,
      AuditAction.update.index,
    ]);
    expect(
        audit.every((row) => row.entityType == AuditEntityType.customer.index),
        isTrue);
  });

  test('rejects missing name or phone before writing', () async {
    await expectLater(
      customers.create(name: '  ', phone: '03001234567'),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      customers.create(name: 'Ayesha', phone: '  '),
      throwsA(isA<ValidationException>()),
    );
    expect(await database.select(database.customers).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('rolls back the customer when its audit write fails', () async {
    await database.customStatement('''
      CREATE TRIGGER reject_customer_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.customer.index}
      BEGIN SELECT RAISE(ABORT, 'audit rejected'); END
    ''');

    await expectLater(
      customers.create(name: 'Ayesha', phone: '03001234567'),
      throwsA(anything),
    );
    expect(await database.select(database.customers).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });
}
