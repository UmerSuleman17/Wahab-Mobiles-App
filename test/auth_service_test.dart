import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/security/pin_credential_hasher.dart';
import 'package:wm_app/data/repositories/auth_repository.dart';
import 'package:wm_app/services/auth_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late AuthService authService;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    authService = AuthService(AuthRepository(database));
  });

  tearDown(() async {
    await database.close();
  });

  String legacyHash(String pin) => base64Encode(utf8.encode('wm_salt_$pin'));

  Future<void> insertAdmin(String pinHash) async {
    await database.into(database.adminEntries).insert(
          AdminEntriesCompanion.insert(
            id: 'admin-1',
            pinHash: pinHash,
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );
  }

  Future<String> storedPinHashFrom(AppDatabase database) async =>
      (await database.select(database.adminEntries).getSingle()).pinHash;

  Future<String> storedPinHash() => storedPinHashFrom(database);

  test('creation accepts only a 4–6 digit PIN', () async {
    for (final invalidPin in ['123', '1234567', '12a4', '１２３４']) {
      await expectLater(
        authService.createAdmin(invalidPin),
        throwsA(isA<ValidationException>()),
      );
      expect(await database.select(database.adminEntries).get(), isEmpty);
    }
  });

  test('each PIN hash uses an independent salt', () async {
    final hasher = PinCredentialHasher();

    final first = await hasher.hash('1234');
    final second = await hasher.hash('1234');

    expect(first, isNot(second));
  });

  test('new admin credentials use a versioned Argon2id record', () async {
    await authService.createAdmin('1234');

    final stored = await storedPinHash();
    expect(stored, startsWith('argon2id\$v=19\$m=19456,t=2,p=1\$'));
    expect(stored, isNot(legacyHash('1234')));
  });

  test('new credentials accept the correct PIN and reject a wrong PIN',
      () async {
    await authService.createAdmin('1234');

    expect(await authService.login('1234'), isTrue);
    expect(await authService.login('4321'), isFalse);
  });

  test('successful login records a value-free admin audit event', () async {
    await authService.createAdmin('1234');

    expect(await authService.login('4321'), isFalse);
    expect(await database.select(database.auditEntries).get(), isEmpty);
    expect(await authService.login('1234'), isTrue);

    final admin = await database.select(database.adminEntries).getSingle();
    final audit = await database.select(database.auditEntries).getSingle();
    expect(audit.action, AuditAction.login.index);
    expect(audit.entityType, AuditEntityType.admin.index);
    expect(audit.entityId, admin.id);
    expect(audit.previousValue, isNull);
    expect(audit.newValue, isNull);
  });

  test('logout records a value-free admin audit event', () async {
    await authService.createAdmin('1234');
    final admin = await database.select(database.adminEntries).getSingle();

    await authService.recordLogout();

    final audit = await database.select(database.auditEntries).getSingle();
    expect(audit.action, AuditAction.logout.index);
    expect(audit.entityType, AuditEntityType.admin.index);
    expect(audit.entityId, admin.id);
    expect(audit.previousValue, isNull);
    expect(audit.newValue, isNull);
  });

  test('legacy credentials migrate only after a successful login', () async {
    final oldHash = legacyHash('2468');
    await insertAdmin(oldHash);

    expect(await authService.login('1357'), isFalse);
    expect(await storedPinHash(), oldHash);

    expect(await authService.login('2468'), isTrue);
    expect(await storedPinHash(), startsWith('argon2id\$v=19\$'));
    final audit = await database.select(database.auditEntries).get();
    expect(audit, hasLength(2));
    expect(
        audit.map((entry) => entry.action), contains(AuditAction.login.index));
  });

  test('legacy migration survives database reopen', () async {
    final directory = await Directory.systemTemp.createTemp('wm-auth-test-');
    await database.close();
    var fileDatabase = AppDatabase(
      NativeDatabase(File('${directory.path}/auth.db')),
    );

    try {
      var fileAuthService = AuthService(AuthRepository(fileDatabase));
      await fileDatabase.into(fileDatabase.adminEntries).insert(
            AdminEntriesCompanion.insert(
              id: 'admin-1',
              pinHash: legacyHash('2468'),
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          );
      expect(await fileAuthService.login('2468'), isTrue);
      expect(
        await storedPinHashFrom(fileDatabase),
        startsWith('argon2id\$v=19\$'),
      );

      await fileDatabase.close();
      fileDatabase = AppDatabase(
        NativeDatabase(File('${directory.path}/auth.db')),
      );
      fileAuthService = AuthService(AuthRepository(fileDatabase));
      expect(await fileAuthService.login('2468'), isTrue);
      expect(
        await storedPinHashFrom(fileDatabase),
        startsWith('argon2id\$v=19\$'),
      );
    } finally {
      await fileDatabase.close();
      await directory.delete(recursive: true);
      database = AppDatabase(NativeDatabase.memory());
      authService = AuthService(AuthRepository(database));
    }
  });

  test('malformed versioned credentials fail closed without mutation',
      () async {
    const malformedHash = 'argon2id\$v=999\$m=1,t=1,p=1\$bad\$bad';
    await insertAdmin(malformedHash);

    expect(await authService.login('1234'), isFalse);
    expect(await storedPinHash(), malformedHash);
  });

  test('failed PIN attempts impose a cooldown that survives service restart',
      () async {
    await authService.createAdmin('1234');
    for (var attempt = 0; attempt < 5; attempt++) {
      expect(await authService.login('9999'), isFalse);
    }

    final restartedService = AuthService(AuthRepository(database));
    await expectLater(
      restartedService.login('1234'),
      throwsA(
        isA<AuthException>().having(
          (error) => error.code,
          'code',
          'LOGIN_LOCKED',
        ),
      ),
    );
  });

  test('PIN change stores the new format and invalidates the old PIN',
      () async {
    await authService.createAdmin('1234');
    await authService.changePin('1234', '9876');

    expect(await storedPinHash(), startsWith('argon2id\$v=19\$'));
    final admin = await database.select(database.adminEntries).getSingle();
    final audit = await database.select(database.auditEntries).getSingle();
    expect(audit.action, AuditAction.update.index);
    expect(audit.entityType, AuditEntityType.admin.index);
    expect(audit.entityId, admin.id);
    expect(audit.previousValue, isNull);
    expect(audit.newValue, isNull);
    expect(await authService.login('1234'), isFalse);
    expect(await authService.login('9876'), isTrue);
  });

  test('PIN change rolls back when its audit write fails', () async {
    await authService.createAdmin('1234');
    final before = await storedPinHash();
    await database.customStatement('''
      CREATE TRIGGER reject_admin_audit
      BEFORE INSERT ON audit_entries
      WHEN NEW.entity_type = ${AuditEntityType.admin.index}
      BEGIN SELECT RAISE(ABORT, 'audit unavailable'); END
    ''');

    await expectLater(
      authService.changePin('1234', '9876'),
      throwsA(isA<Exception>()),
    );
    expect(await storedPinHash(), before);
    expect(await database.select(database.auditEntries).get(), isEmpty);
  });

  test('PIN change rejects an invalid replacement PIN', () async {
    await authService.createAdmin('1234');
    final before = await storedPinHash();

    await expectLater(
      authService.changePin('1234', '12ab'),
      throwsA(isA<ValidationException>()),
    );
    expect(await storedPinHash(), before);
  });
}
