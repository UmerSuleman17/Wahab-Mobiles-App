import 'package:drift/drift.dart';

import 'package:wm_app/core/database/tables/products_table.dart';

/// A stock-keeping variant belonging to a catalog product.
class ProductVariants extends Table {
  TextColumn get id => text()();
  TextColumn get productId =>
      text().references(Products, #id, onDelete: KeyAction.cascade)();
  TextColumn get ram => text().nullable()();
  TextColumn get storage => text().nullable()();
  TextColumn get color => text().nullable()();
  TextColumn get sku => text().nullable()();
  TextColumn get barcode => text().nullable()();
  RealColumn get purchasePrice => real()();
  RealColumn get sellingPrice => real()();
  RealColumn get quantity => real().withDefault(const Constant(0))();
  IntColumn get minStock => integer().withDefault(const Constant(5))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
