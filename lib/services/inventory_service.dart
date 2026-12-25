import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/repositories/inventory_repository.dart';

class InventoryService {
  InventoryService(this._db);

  final AppDatabase _db;
  late final _ledger = Ledger(_db);
  late final _repo = InventoryRepository(_db);

  Future<Product> moveStock({
    required String productId,
    required double delta,
    required StockTransactionType type,
    required double unitPrice,
    String? variantId,
    String? referenceId,
    String? reason,
    bool allowNegative = false,
  }) async {
    if (productId.trim().isEmpty) {
      throw const ValidationException('Product is required');
    }
    if (!delta.isFinite || delta == 0) {
      throw const ValidationException(
        'Stock movement must be finite and non-zero',
      );
    }
    if (!unitPrice.isFinite || unitPrice < 0) {
      throw const ValidationException(
        'Stock movement unit price must be finite and zero or greater',
      );
    }
    if (variantId != null && variantId.trim().isEmpty) {
      throw const ValidationException('Product variant is required');
    }
    final expectedSign = switch (type) {
      StockTransactionType.stockIn || StockTransactionType.saleReturn => 1,
      StockTransactionType.stockOut ||
      StockTransactionType.purchaseReturn =>
        -1,
      StockTransactionType.adjustment => 0,
    };
    if (expectedSign != 0 && delta.sign != expectedSign) {
      throw const ValidationException(
        'Stock movement direction does not match its transaction type',
      );
    }

    return _db.transaction(
      () => _ledger.moveStock(
        productId: productId,
        delta: delta,
        type: type,
        unitPrice: unitPrice,
        variantId: variantId,
        referenceId: referenceId,
        reason: reason,
        allowNegative: allowNegative,
      ),
    );
  }

  Future<List<StockTransaction>> getProductHistory(String productId) {
    return _repo.getProductHistory(productId);
  }

  Future<List<StockTransaction>> getTransactionsByDateRange(
    DateTime start,
    DateTime end,
  ) {
    return _repo.getTransactionsByDateRange(start, end);
  }
}
