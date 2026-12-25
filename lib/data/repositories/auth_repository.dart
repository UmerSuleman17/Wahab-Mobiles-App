import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/tables/admin_table.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';

/// Repository for admin authentication operations.
///
/// Manages admin PIN creation, validation, and updates
/// via the [AdminEntries] table.
class AuthRepository {
  static const _pinAttemptSettingsKey = 'wm_app.security.admin_pin_attempts';

  AuthRepository(this._db);

  final AppDatabase _db;

  /// Retrieves the admin entry, or null if no admin exists yet.
  Future<AdminEntry?> getAdmin() async {
    final query = _db.select(_db.adminEntries);
    final results = await query.get();
    return results.isEmpty ? null : results.first;
  }

  /// Creates the initial admin record with the given [pinHash].
  ///
  /// Throws [DuplicateRecordException] if an admin already exists.
  Future<void> createAdmin(String pinHash) async {
    await _db.transaction(() async {
      final existing = await getAdmin();
      if (existing != null) {
        throw const DuplicateRecordException('admin', 'default');
      }

      await _db.into(_db.adminEntries).insert(
            AdminEntriesCompanion.insert(
              id: IdGenerator.generate(),
              pinHash: pinHash,
              createdAt: DateTime.now(),
            ),
          );
    });
  }

  /// Replaces a credential only if it still has the expected prior value.
  ///
  /// The compare and update run in one transaction to avoid overwriting a
  /// concurrent PIN change during legacy migration or PIN replacement.
  Future<bool> replacePinHash({
    required String id,
    required String expectedPinHash,
    required String newPinHash,
  }) {
    return _db.transaction(() async {
      final current = await (_db.select(_db.adminEntries)
            ..where((entry) => entry.id.equals(id)))
          .getSingleOrNull();
      if (current == null || current.pinHash != expectedPinHash) return false;

      await (_db.update(_db.adminEntries)
            ..where((entry) => entry.id.equals(id)))
          .write(AdminEntriesCompanion(pinHash: Value(newPinHash)));
      await _db.into(_db.auditEntries).insert(
            AuditEntriesCompanion.insert(
              id: IdGenerator.generate(),
              action: AuditAction.update.index,
              entityType: AuditEntityType.admin.index,
              entityId: id,
              createdAt: DateTime.now(),
            ),
          );
      return true;
    });
  }

  Future<DateTime?> getPinLoginLockout() async {
    final setting = await (_db.select(_db.appSettings)
          ..where((entry) => entry.key.equals(_pinAttemptSettingsKey)))
        .getSingleOrNull();
    final lockedUntil = _decodePinAttempts(setting?.value).lockedUntil;
    if (lockedUntil == null || !lockedUntil.isAfter(DateTime.now())) {
      return null;
    }
    return lockedUntil;
  }

  /// Records an invalid attempt and returns the new lockout deadline, if any.
  Future<DateTime?> recordFailedPinLogin() {
    return _db.transaction(() async {
      final setting = await (_db.select(_db.appSettings)
            ..where((entry) => entry.key.equals(_pinAttemptSettingsKey)))
          .getSingleOrNull();
      final state = _decodePinAttempts(setting?.value);
      final now = DateTime.now();
      if (state.lockedUntil?.isAfter(now) ?? false) return state.lockedUntil;

      final failures = math.min(state.failures + 1, 30);
      DateTime? lockedUntil;
      if (failures >= 5) {
        var lockoutSeconds = 30;
        for (var attempt = 5; attempt < failures; attempt++) {
          lockoutSeconds = math.min(lockoutSeconds * 2, 900);
        }
        lockedUntil = now.add(Duration(seconds: lockoutSeconds));
      }

      final value = jsonEncode({
        'version': 1,
        'failures': failures,
        'lockedUntilMs': lockedUntil?.toUtc().millisecondsSinceEpoch,
      });
      await _db.into(_db.appSettings).insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: _pinAttemptSettingsKey,
              value: value,
            ),
          );
      return lockedUntil;
    });
  }

  Future<void> clearPinLoginAttempts() async {
    await (_db.delete(_db.appSettings)
          ..where((entry) => entry.key.equals(_pinAttemptSettingsKey)))
        .go();
  }

  Future<void> recordSuccessfulPinLogin(String adminId) {
    return _db.transaction(() async {
      await clearPinLoginAttempts();
      await _db.into(_db.auditEntries).insert(
            AuditEntriesCompanion.insert(
              id: IdGenerator.generate(),
              action: AuditAction.login.index,
              entityType: AuditEntityType.admin.index,
              entityId: adminId,
              createdAt: DateTime.now(),
            ),
          );
    });
  }

  Future<void> recordLogout(String adminId) async {
    await _db.into(_db.auditEntries).insert(
          AuditEntriesCompanion.insert(
            id: IdGenerator.generate(),
            action: AuditAction.logout.index,
            entityType: AuditEntityType.admin.index,
            entityId: adminId,
            createdAt: DateTime.now(),
          ),
        );
  }

  static _PinAttemptState _decodePinAttempts(String? value) {
    if (value == null) return const _PinAttemptState(failures: 0);
    try {
      final data = jsonDecode(value) as Map<String, dynamic>;
      if (data['version'] != 1 || data['failures'] is! int) {
        return const _PinAttemptState(failures: 4);
      }
      final failures = (data['failures'] as int).clamp(0, 30);
      final lockoutMs = data['lockedUntilMs'];
      final lockedUntil = lockoutMs is int
          ? DateTime.fromMillisecondsSinceEpoch(lockoutMs, isUtc: true)
          : null;
      return _PinAttemptState(failures: failures, lockedUntil: lockedUntil);
    } on FormatException {
      return const _PinAttemptState(failures: 4);
    } on TypeError {
      return const _PinAttemptState(failures: 4);
    }
  }
}

class _PinAttemptState {
  const _PinAttemptState({required this.failures, this.lockedUntil});

  final int failures;
  final DateTime? lockedUntil;
}
