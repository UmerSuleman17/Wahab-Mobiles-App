import 'package:drift/drift.dart';

import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/data/repositories/category_repository.dart';

class CategoryService {
  CategoryService(this._db, {CategoryRepository? categories})
      : _categories = categories ?? CategoryRepository(_db);

  final AppDatabase _db;
  final CategoryRepository _categories;
  late final _ledger = Ledger(_db);

  Future<String> create({required String name}) async {
    final normalizedName = _validateName(name);
    return _db.transaction(() async {
      final id = IdGenerator.generate();
      await _categories.create(
        CategoriesCompanion.insert(id: id, name: normalizedName),
      );
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.category,
        entityId: id,
        newValue: 'Name: $normalizedName',
      );
      return id;
    });
  }

  Future<void> update(String id, {required String name}) async {
    final normalizedName = _validateName(name);
    await _db.transaction(() async {
      final current = await _categories.getById(id);
      if (current.name == normalizedName) return;
      await _categories.update(
        id,
        CategoriesCompanion(name: Value(normalizedName)),
      );
      await _ledger.audit(
        action: AuditAction.update,
        entityType: AuditEntityType.category,
        entityId: id,
        previousValue: 'Name: ${current.name}',
        newValue: 'Name: $normalizedName',
      );
    });
  }

  Future<void> delete(String id) async {
    await _db.transaction(() async {
      final category = await _categories.getById(id);
      final product = await (_db.select(_db.products)
            ..where((row) => row.categoryId.equals(id))
            ..limit(1))
          .getSingleOrNull();
      if (product != null) {
        throw const ValidationException(
          'A category assigned to a product cannot be deleted.',
        );
      }
      await _categories.delete(id);
      await _ledger.audit(
        action: AuditAction.delete,
        entityType: AuditEntityType.category,
        entityId: id,
        previousValue: 'Name: ${category.name}',
      );
    });
  }

  String _validateName(String name) {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) {
      throw const ValidationException('Category name is required.');
    }
    return normalizedName;
  }
}
