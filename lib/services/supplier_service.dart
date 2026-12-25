import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/supplier_repository.dart';

/// Validates supplier edits and commits them with their audit history.
class SupplierService {
  SupplierService(this._db, {SupplierRepository? suppliers})
      : _suppliers = suppliers ?? SupplierRepository(_db);

  final AppDatabase _db;
  final SupplierRepository _suppliers;
  late final _ledger = Ledger(_db);

  Future<String> create({
    required String name,
    String? phone,
    String? email,
    String? address,
    String? notes,
  }) async {
    final normalizedName = _validateName(name);
    return _db.transaction(() async {
      final id = await _suppliers.create(
        name: normalizedName,
        phone: phone,
        email: email,
        address: address,
        notes: notes,
      );
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.supplier,
        entityId: id,
        newValue: 'Name: $normalizedName',
      );
      return id;
    });
  }

  Future<void> update(
    String id, {
    required String name,
    String? phone,
    String? email,
    String? address,
    String? notes,
  }) async {
    final normalizedName = _validateName(name);
    await _db.transaction(() async {
      final current = await _suppliers.getById(id);
      await _suppliers.update(
        id,
        name: normalizedName,
        phone: phone,
        email: email,
        address: address,
        notes: notes,
      );
      await _ledger.audit(
        action: AuditAction.update,
        entityType: AuditEntityType.supplier,
        entityId: id,
        previousValue: 'Name: ${current.name}',
        newValue: 'Name: $normalizedName',
      );
    });
  }

  Future<void> delete(String id) async {
    await _db.transaction(() async {
      final current = await _suppliers.getById(id);
      await _suppliers.deleteInTransaction(id);
      await _ledger.audit(
        action: AuditAction.delete,
        entityType: AuditEntityType.supplier,
        entityId: id,
        previousValue: 'Name: ${current.name}',
      );
    });
  }

  String _validateName(String name) {
    final value = name.trim();
    if (value.isEmpty) {
      throw const ValidationException('Supplier name is required.');
    }
    return value;
  }
}
