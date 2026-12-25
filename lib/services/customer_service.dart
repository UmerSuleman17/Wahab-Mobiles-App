import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/customer_repository.dart';

class CustomerService {
  CustomerService(this._db, {CustomerRepository? customers})
      : _customers = customers ?? CustomerRepository(_db);

  final AppDatabase _db;
  final CustomerRepository _customers;
  late final _ledger = Ledger(_db);

  Future<String> create({
    required String name,
    required String phone,
    String? address,
    String? notes,
  }) async {
    _validate(name, phone);
    return _db.transaction(() async {
      final id = await _customers.create(
        name: name,
        phone: phone,
        address: address,
        notes: notes,
      );
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.customer,
        entityId: id,
        newValue: 'Customer details created',
      );
      return id;
    });
  }

  Future<void> update(
    String id, {
    required String name,
    required String phone,
    String? address,
    String? notes,
  }) async {
    _validate(name, phone);
    await _db.transaction(() async {
      await _customers.update(
        id,
        name: name,
        phone: phone,
        address: address,
        notes: notes,
      );
      await _ledger.audit(
        action: AuditAction.update,
        entityType: AuditEntityType.customer,
        entityId: id,
        newValue: 'Customer details updated',
      );
    });
  }

  static void _validate(String name, String phone) {
    if (name.trim().isEmpty) {
      throw const ValidationException('Customer name is required.');
    }
    if (phone.trim().isEmpty) {
      throw const ValidationException('Customer phone number is required.');
    }
  }
}
