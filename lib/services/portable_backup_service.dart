import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/helpers.dart';
import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';

const _backupFormat = 'wm_app_backup';
const _backupFormatVersion = 1;
const _encryptedBackupFormatVersion = 2;
const _backupPassphraseMinLength = 12;
const _supportedPreviousSchemaVersions = {4, 5};
final _backupKdf = Argon2id(
  memory: 19456,
  parallelism: 1,
  iterations: 2,
  hashLength: 32,
);
final _backupCipher = AesGcm.with256bits();
final _backupAad = utf8.encode('$_backupFormat:$_encryptedBackupFormatVersion');
const _bankAccountReferenceColumns = {
  'sales': {'bank_account_id'},
  'purchases': {'bank_account_id'},
  'customer_payments': {'bank_account_id'},
  'supplier_payments': {'bank_account_id'},
  'expenses': {'bank_account_id'},
};

/// A validated backup summary. The validated row snapshot is kept private so
/// restore applies exactly the payload the caller inspected.
final class PortableBackupSummary {
  PortableBackupSummary._({
    required this.exportedAtUtc,
    required this.isEncrypted,
    required Map<String, int> rowCounts,
    required Map<String, List<Map<String, Object?>>> tables,
  })  : rowCounts = Map.unmodifiable(rowCounts),
        _tables = Map<String, List<Map<String, Object?>>>.unmodifiable({
          for (final entry in tables.entries)
            entry.key: List<Map<String, Object?>>.unmodifiable(
              entry.value.map((row) => Map<String, Object?>.unmodifiable(row)),
            ),
        });

  final DateTime exportedAtUtc;
  final bool isEncrypted;
  final Map<String, int> rowCounts;
  final Map<String, List<Map<String, Object?>>> _tables;
}

/// Exports and restores a complete logical snapshot of the local database.
///
/// Backups contain SQL-level JSON scalar values and are portable between the
/// native and web database implementations.
abstract interface class PortableBackupStore {
  Future<Uint8List> exportBackup({required String passphrase});

  Future<PortableBackupSummary> inspectBackup(
    Uint8List bytes, {
    String? passphrase,
  });

  Future<void> restoreBackup(PortableBackupSummary backup);
}

final class PortableBackupService implements PortableBackupStore {
  PortableBackupService(this._database);

  final AppDatabase _database;

  List<TableInfo<Table, Object?>> get _tables =>
      _database.allTables.toList(growable: false);

  /// Encodes a transactionally consistent snapshot of every application table.
  @override
  Future<Uint8List> exportBackup({required String passphrase}) async {
    if (passphrase.length < _backupPassphraseMinLength) {
      throw const FormatException(
        'Backup passphrase must contain at least 12 characters.',
      );
    }

    late final Map<String, List<Map<String, Object?>>> tables;
    await _database.transaction(() async {
      tables = <String, List<Map<String, Object?>>>{};
      for (final table in _tables) {
        final columns = table.$columns.toList(growable: false);
        final selectedColumns = columns.map((column) => _quote(column.name));
        final rows = await _database
            .customSelect(
              'SELECT ${selectedColumns.join(', ')} '
              'FROM ${_quote(table.actualTableName)}',
            )
            .get();
        tables[table.actualTableName] = [
          for (final row in rows)
            {
              for (final column in columns)
                column.name: _jsonScalar(row.data[column.name]),
            },
        ];
      }
    });

    final envelope = <String, Object?>{
      'format': _backupFormat,
      'formatVersion': _backupFormatVersion,
      'schemaVersion': _database.schemaVersion,
      'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'tables': tables,
    };
    final salt = randomBytes(16);
    final key = await _backupKdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    final encrypted = await _backupCipher.encrypt(
      utf8.encode(jsonEncode(envelope)),
      secretKey: key,
      aad: _backupAad,
    );
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': _backupFormat,
          'formatVersion': _encryptedBackupFormatVersion,
          'kdf': 'argon2id',
          'salt': _encodeBytes(salt),
          'nonce': _encodeBytes(encrypted.nonce),
          'cipherText': _encodeBytes(encrypted.cipherText),
          'mac': _encodeBytes(encrypted.mac.bytes),
        }),
      ),
    );
    await _database.transaction(
      () => Ledger(_database).audit(
        action: AuditAction.backup,
        entityType: AuditEntityType.backup,
        entityId: 'portable',
        newValue: 'Portable backup exported.',
      ),
    );
    return bytes;
  }

  /// Validates the format and every table/row shape without writing data.
  @override
  Future<PortableBackupSummary> inspectBackup(
    Uint8List bytes, {
    String? passphrase,
  }) async {
    final Object? encoded;
    try {
      encoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      rethrow;
    } on Object catch (error) {
      throw FormatException('Backup is not valid UTF-8 JSON: $error');
    }

    final outer = _asStringMap(encoded, 'backup envelope');
    if (outer['format'] != _backupFormat) {
      throw const FormatException('Unsupported backup format.');
    }

    final Object? decoded;
    final bool isEncrypted;
    if (outer['formatVersion'] == _encryptedBackupFormatVersion) {
      if (passphrase == null) {
        throw const BackupPassphraseRequiredException();
      }
      try {
        decoded = jsonDecode(
          utf8.decode(await _decrypt(outer, passphrase)),
        );
      } on Object {
        throw const FormatException(
          'Backup could not be decrypted; check the passphrase or file.',
        );
      }
      isEncrypted = true;
    } else if (outer['formatVersion'] == _backupFormatVersion) {
      decoded = encoded;
      isEncrypted = false;
    } else {
      throw const FormatException('Unsupported backup format version.');
    }

    final envelope = _asStringMap(decoded, 'backup envelope');
    _expectKeys(
      envelope,
      const {
        'format',
        'formatVersion',
        'schemaVersion',
        'exportedAtUtc',
        'tables',
      },
      'backup envelope',
    );
    if (envelope['format'] != _backupFormat) {
      throw const FormatException('Unsupported backup format.');
    }
    if (envelope['formatVersion'] != _backupFormatVersion) {
      throw const FormatException('Unsupported backup format version.');
    }
    final schemaVersion = envelope['schemaVersion'];
    if (schemaVersion is! int ||
        (schemaVersion != _database.schemaVersion &&
            !_supportedPreviousSchemaVersions.contains(schemaVersion))) {
      throw const FormatException('Backup database schema is unsupported.');
    }

    final timestampValue = envelope['exportedAtUtc'];
    if (timestampValue is! String) {
      throw const FormatException('Backup timestamp is missing or invalid.');
    }
    final DateTime exportedAtUtc;
    try {
      exportedAtUtc = DateTime.parse(timestampValue);
    } on FormatException {
      throw const FormatException('Backup timestamp is invalid.');
    }
    if (!exportedAtUtc.isUtc) {
      throw const FormatException('Backup timestamp must be UTC.');
    }

    final encodedTables = _asStringMap(envelope['tables'], 'tables');
    final tableByName = {
      for (final table in _tables) table.actualTableName: table
    };
    final expectedTableNames = tableByName.keys.toSet();
    final isPreviousSchema = schemaVersion < _database.schemaVersion;
    final hasNoBankAccountTable = schemaVersion == 4;
    final acceptedTableNames = hasNoBankAccountTable
        ? expectedTableNames.difference(const {'bank_accounts'})
        : expectedTableNames;
    _expectKeys(encodedTables, acceptedTableNames, 'tables');

    final rowsByTable = <String, List<Map<String, Object?>>>{};
    final rowCounts = <String, int>{};
    for (final entry in tableByName.entries) {
      final tableName = entry.key;
      final expectedColumns =
          entry.value.$columns.map((column) => column.name).toSet();
      final rawRows = encodedTables[tableName];
      if (hasNoBankAccountTable && tableName == 'bank_accounts') {
        rowsByTable[tableName] = <Map<String, Object?>>[];
        rowCounts[tableName] = 0;
        continue;
      }
      if (rawRows is! List) {
        throw FormatException('Table "$tableName" must contain a row list.');
      }

      final rows = <Map<String, Object?>>[];
      final absentReferenceColumns = isPreviousSchema
          ? (_bankAccountReferenceColumns[tableName] ?? const <String>{})
          : const <String>{};
      final inputColumns = expectedColumns.difference(absentReferenceColumns);
      for (var index = 0; index < rawRows.length; index++) {
        final row = _asStringMap(rawRows[index], 'row $index in $tableName');
        _expectKeys(row, inputColumns, 'row $index in $tableName');
        final values = <String, Object?>{};
        for (final column in expectedColumns) {
          final value = inputColumns.contains(column) ? row[column] : null;
          if (!_isSqlJsonScalar(value)) {
            throw FormatException(
              'Column "$tableName.$column" contains an unsupported value.',
            );
          }
          values[column] = value;
        }
        rows.add(values);
      }

      rowsByTable[tableName] = rows;
      rowCounts[tableName] = rows.length;
    }

    return PortableBackupSummary._(
      exportedAtUtc: exportedAtUtc,
      isEncrypted: isEncrypted,
      rowCounts: rowCounts,
      tables: rowsByTable,
    );
  }

  /// Replaces all application rows in one transaction using foreign-key order.
  @override
  Future<void> restoreBackup(PortableBackupSummary backup) async {
    final currentNames = _tables.map((table) => table.actualTableName).toSet();
    _expectKeys(backup._tables, currentNames, 'validated backup tables');

    final tablesInParentFirstOrder = await _tablesInParentFirstOrder();
    await _database.customStatement('PRAGMA foreign_keys = ON');
    await _database.transaction(() async {
      for (final table in tablesInParentFirstOrder.reversed) {
        await _database.customStatement(
          'DELETE FROM ${_quote(table.actualTableName)}',
        );
      }

      for (final table in tablesInParentFirstOrder) {
        final tableName = table.actualTableName;
        final columns = table.$columns.map((column) => column.name).toList();
        final sql = 'INSERT INTO ${_quote(tableName)} '
            '(${columns.map(_quote).join(', ')}) '
            'VALUES (${List.filled(columns.length, '?').join(', ')})';
        for (final row in backup._tables[tableName]!) {
          await _database.customStatement(
            sql,
            [
              for (final column in columns)
                if (tableName == 'bank_accounts' &&
                    column == 'requires_reentry')
                  true
                else
                  row[column],
            ],
          );
        }
      }

      final violations =
          await _database.customSelect('PRAGMA foreign_key_check').get();
      if (violations.isNotEmpty) {
        throw const FormatException('Backup contains broken foreign-key rows.');
      }
      await Ledger(_database).audit(
        action: AuditAction.restore,
        entityType: AuditEntityType.backup,
        entityId: 'portable',
        newValue: 'Portable backup restored.',
      );
    });
  }

  Future<List<int>> _decrypt(
    Map<String, Object?> envelope,
    String passphrase,
  ) async {
    _expectKeys(
      envelope,
      const {
        'format',
        'formatVersion',
        'kdf',
        'salt',
        'nonce',
        'cipherText',
        'mac',
      },
      'encrypted backup envelope',
    );
    if (envelope['kdf'] != 'argon2id' ||
        passphrase.length < _backupPassphraseMinLength) {
      throw const FormatException('Encrypted backup parameters are invalid.');
    }

    final salt = _decodeBytes(envelope['salt'], 'salt');
    final nonce = _decodeBytes(envelope['nonce'], 'nonce');
    final cipherText = _decodeBytes(envelope['cipherText'], 'cipher text');
    final mac = _decodeBytes(envelope['mac'], 'authentication tag');
    if (salt.length != 16 || nonce.length != 12 || mac.length != 16) {
      throw const FormatException('Encrypted backup parameters are invalid.');
    }

    final key = await _backupKdf.deriveKeyFromPassword(
      password: passphrase,
      nonce: salt,
    );
    return _backupCipher.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: key,
      aad: _backupAad,
    );
  }

  Future<List<TableInfo<Table, Object?>>> _tablesInParentFirstOrder() async {
    final tables = _tables;
    final names = {for (final table in tables) table.actualTableName};
    final parents = <String, Set<String>>{};
    for (final table in tables) {
      final rows = await _database
          .customSelect(
              'PRAGMA foreign_key_list(${_quote(table.actualTableName)})')
          .get();
      parents[table.actualTableName] = {
        for (final row in rows)
          if (row.data['table'] is String &&
              names.contains(row.data['table'] as String))
            row.data['table'] as String,
      };
    }

    final tableByName = {
      for (final table in tables) table.actualTableName: table
    };
    final orderedNames = <String>[];
    final visiting = <String>{};
    final visited = <String>{};

    void visit(String tableName) {
      if (visited.contains(tableName)) return;
      if (!visiting.add(tableName)) {
        throw StateError(
            'Database schema has a circular foreign-key dependency.');
      }
      for (final parent in parents[tableName]!) {
        visit(parent);
      }
      visiting.remove(tableName);
      visited.add(tableName);
      orderedNames.add(tableName);
    }

    for (final table in tables) {
      visit(table.actualTableName);
    }
    return [for (final name in orderedNames) tableByName[name]!];
  }
}

final class BackupPassphraseRequiredException implements Exception {
  const BackupPassphraseRequiredException();
}

Map<String, Object?> _asStringMap(Object? value, String label) {
  if (value is! Map || value.keys.any((key) => key is! String)) {
    throw FormatException('$label must be an object with string keys.');
  }
  return {for (final entry in value.entries) entry.key as String: entry.value};
}

void _expectKeys(
    Map<String, Object?> values, Set<String> expected, String label) {
  if (values.keys.toSet().difference(expected).isNotEmpty ||
      expected.difference(values.keys.toSet()).isNotEmpty) {
    throw FormatException('$label has missing or unexpected fields.');
  }
}

bool _isSqlJsonScalar(Object? value) =>
    value == null ||
    value is String ||
    value is bool ||
    (value is num && value.isFinite);

Object? _jsonScalar(Object? value) {
  if (!_isSqlJsonScalar(value)) {
    throw const FormatException(
        'Database contains a value unsupported by JSON backups.');
  }
  return value;
}

String _quote(String identifier) => '"${identifier.replaceAll('"', '""')}"';

String _encodeBytes(List<int> bytes) =>
    base64UrlEncode(bytes).replaceAll('=', '');

List<int> _decodeBytes(Object? value, String label) {
  if (value is! String ||
      value.isEmpty ||
      !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value)) {
    throw FormatException('Encrypted backup $label is invalid.');
  }
  try {
    return base64Url.decode(base64Url.normalize(value));
  } on FormatException {
    throw FormatException('Encrypted backup $label is invalid.');
  }
}
