import 'dart:ffi';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/services/category_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late CategoryService service;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    service = CategoryService(database);
  });

  tearDown(() async => database.close());

  test('create trims the name and records a category audit event', () async {
    final id = await service.create(name: '  Phones  ');

    final category = await database.select(database.categories).getSingle();
    final audit = await database.select(database.auditEntries).getSingle();
    expect(category.id, id);
    expect(category.name, 'Phones');
    expect(audit.action, AuditAction.create.index);
    expect(audit.entityType, AuditEntityType.category.index);
    expect(audit.entityId, id);
    expect(audit.newValue, 'Name: Phones');
  });

  test('update trims the name and records previous and new names', () async {
    final id = await service.create(name: 'Phones');

    await service.update(id, name: '  Mobile phones  ');

    final category = await database.select(database.categories).getSingle();
    final audits = await (database.select(database.auditEntries)
          ..orderBy([(row) => OrderingTerm.asc(row.createdAt)]))
        .get();
    expect(category.name, 'Mobile phones');
    expect(audits, hasLength(2));
    expect(audits.last.action, AuditAction.update.index);
    expect(audits.last.entityType, AuditEntityType.category.index);
    expect(audits.last.previousValue, 'Name: Phones');
    expect(audits.last.newValue, 'Name: Mobile phones');
  });

  test('rejects blank and duplicate names without writes', () async {
    await service.create(name: 'Phones');

    await expectLater(
      service.create(name: '   '),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.create(name: 'Phones'),
      throwsA(isA<DuplicateRecordException>()),
    );

    expect(await database.select(database.categories).get(), hasLength(1));
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('cannot delete a category used by a product', () async {
    final id = await service.create(name: 'Phones');
    final now = DateTime.now();
    await database.into(database.products).insert(
          ProductsCompanion.insert(
            id: 'phone-1',
            name: 'Phone',
            categoryId: Value(id),
            purchasePrice: 100,
            sellingPrice: 120,
            createdAt: now,
            updatedAt: now,
          ),
        );

    await expectLater(
      service.delete(id),
      throwsA(isA<ValidationException>()),
    );

    expect(await database.select(database.categories).get(), hasLength(1));
    expect(await database.select(database.auditEntries).get(), hasLength(1));
  });

  test('deletes unused categories and audits the deletion', () async {
    final id = await service.create(name: 'Phones');

    await service.delete(id);

    expect(await database.select(database.categories).get(), isEmpty);
    final audit = await (database.select(database.auditEntries)
          ..where((row) => row.action.equals(AuditAction.delete.index)))
        .getSingle();
    expect(audit.entityType, AuditEntityType.category.index);
    expect(audit.entityId, id);
    expect(audit.previousValue, 'Name: Phones');
  });

  test('rolls back category creation when audit insertion fails', () async {
    await database.customStatement('''
      CREATE TRIGGER reject_category_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.category.index}
        AND NEW.action = ${AuditAction.create.index}
      BEGIN SELECT RAISE(ABORT, 'audit unavailable'); END
    ''');

    await expectLater(service.create(name: 'Phones'), throwsA(anything));

    expect(await database.select(database.categories).get(), isEmpty);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });
}
