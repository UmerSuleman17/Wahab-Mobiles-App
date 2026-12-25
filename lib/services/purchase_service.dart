import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/product_variant_repository.dart';
import 'package:wm_app/services/transaction_input_validator.dart';
import 'package:wm_app/services/bank_account_payment_validator.dart';
import 'package:wm_app/services/supplier_payment_service.dart';

class PurchaseService {
  PurchaseService(this._db);

  final AppDatabase _db;
  late final _ledger = Ledger(_db);
  late final _variants = ProductVariantRepository(_db);

  Future<String> createPurchase(
    String supplierId,
    List<LineItemInput> items,
    PaymentMethod method,
    PaymentStatus status, {
    double discount = 0,
    double amountPaid = 0,
    String? notes,
    String? bankAccountId,
  }) async {
    TransactionInputValidator.requiredId(supplierId, 'Supplier');
    final subtotal = TransactionInputValidator.lineItemsSubtotal(items);
    final normalizedDiscount = TransactionInputValidator.discount(
      amount: discount,
      subtotal: subtotal,
    );
    final total = roundMoney(subtotal - normalizedDiscount);
    final normalizedAmountPaid = status == PaymentStatus.paid && amountPaid == 0
        ? total
        : TransactionInputValidator.boundedPayment(
            amount: amountPaid,
            outstanding: total,
          );
    if (amountPaid > 0 && normalizedAmountPaid == 0) {
      throw const InvalidAmountException(
        'Payment amount must be at least one minor currency unit',
      );
    }

    switch (status) {
      case PaymentStatus.paid:
        if (normalizedAmountPaid < total) {
          throw const ValidationException(
            'A paid purchase must have its full amount paid',
          );
        }
        break;
      case PaymentStatus.partiallyPaid:
        if (normalizedAmountPaid <= 0 || normalizedAmountPaid >= total) {
          throw const ValidationException(
            'A partially paid purchase must have a partial payment',
          );
        }
        break;
      case PaymentStatus.pending:
      case PaymentStatus.overdue:
        if (normalizedAmountPaid != 0) {
          throw const ValidationException(
            'An unpaid purchase cannot include a payment amount',
          );
        }
        break;
    }

    return _db.transaction(() async {
      await validateBankAccountForPayment(
        database: _db,
        method: method,
        amount: normalizedAmountPaid,
        bankAccountId: bankAccountId,
      );
      final supplier = await (_db.select(_db.suppliers)
            ..where((row) => row.id.equals(supplierId)))
          .getSingleOrNull();
      if (supplier == null) {
        throw RecordNotFoundException('Supplier', supplierId);
      }
      await _requireProducts(items);
      final now = DateTime.now();
      final purchaseId = IdGenerator.generate();

      // Create the transaction first so the receipt reference is valid.
      await _db.into(_db.purchases).insert(
            PurchasesCompanion.insert(
              id: purchaseId,
              supplierId: supplierId,
              total: total,
              discount: Value(normalizedDiscount),
              amountPaid: Value(normalizedAmountPaid),
              paymentMethod: method.index,
              bankAccountId: Value(bankAccountId),
              paymentStatus: status.index,
              notes: Value(notes),
              createdAt: now,
            ),
          );

      final receipt = await _ledger.createReceipt(
        type: ReceiptType.purchase,
        transactionId: purchaseId,
        total: total,
        at: now,
      );
      await (_db.update(_db.purchases)
            ..where((row) => row.id.equals(purchaseId)))
          .write(PurchasesCompanion(receiptId: Value(receipt.id)));

      // 3. Create Items and Update Inventory
      for (final item in items) {
        final variant = await _resolveVariant(item);
        final itemId = IdGenerator.generate();
        final itemTotal = roundMoney(item.quantity * item.unitPrice);

        await _db.into(_db.purchaseItems).insert(
              PurchaseItemsCompanion.insert(
                id: itemId,
                purchaseId: purchaseId,
                productId: item.productId,
                variantId: Value(variant.id),
                quantity: item.quantity,
                unitPrice: item.unitPrice,
                total: itemTotal,
              ),
            );

        await _ledger.moveStock(
          productId: item.productId,
          variantId: variant.id,
          delta: item.quantity,
          type: StockTransactionType.stockIn,
          unitPrice: item.unitPrice,
          referenceId: purchaseId,
          reason: 'Purchase #${receipt.receiptNumber}',
          allowNegative: true,
          at: now,
        );
      }

      // 4. Record Cash Outflow if Paid in Cash
      if (method == PaymentMethod.cash && normalizedAmountPaid > 0) {
        await _ledger.addCash(
          type: CashEntryType.cashPurchase,
          signedAmount: -normalizedAmountPaid,
          description: 'Cash purchase #${receipt.receiptNumber}',
          referenceId: purchaseId,
          at: now,
        );
      }

      // 5. Audit Log
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.purchase,
        entityId: purchaseId,
        newValue: 'Total: $total, Paid: $normalizedAmountPaid',
      );

      return purchaseId;
    });
  }

  Future<void> voidPurchase(String purchaseId) async {
    await _db.transaction(() async {
      final purchase = await (_db.select(_db.purchases)
            ..where((t) => t.id.equals(purchaseId)))
          .getSingleOrNull();
      if (purchase == null) {
        throw RecordNotFoundException('Purchase', purchaseId);
      }
      if (purchase.isVoided) return;

      final supplierBalance = await SupplierPaymentService(_db)
          .getSupplierBalance(purchase.supplierId);
      final balanceAfterVoid =
          roundMoney(supplierBalance - (purchase.total - purchase.amountPaid));
      if (balanceAfterVoid < -0.009) {
        throw const ValidationException(
          'Cannot void this purchase while supplier payments exceed the '
          'remaining purchase balance. Reverse or reconcile those payments first.',
        );
      }

      // 1. Mark Voided
      await (_db.update(_db.purchases)..where((t) => t.id.equals(purchaseId)))
          .write(
        const PurchasesCompanion(
          isVoided: Value(true),
        ),
      );

      // 2. Reverse Stock
      final items = await (_db.select(_db.purchaseItems)
            ..where((t) => t.purchaseId.equals(purchaseId)))
          .get();

      final allowNegative = await _ledger.allowNegativeStock();
      for (final item in items) {
        await _ledger.moveStock(
          productId: item.productId,
          variantId: item.variantId,
          delta: -item.quantity,
          type: StockTransactionType.purchaseReturn,
          unitPrice: item.unitPrice,
          referenceId: purchaseId,
          reason: 'Voided purchase #$purchaseId',
          allowNegative: allowNegative,
        );
      }

      // 3. Reverse Cash
      await _ledger.reverseCash(
        referenceIds: [purchaseId],
        description: 'Reversal for voided purchase #$purchaseId',
        reversalReferenceId: purchaseId,
      );

      // 4. Audit Log
      await _ledger.audit(
        action: AuditAction.void_,
        entityType: AuditEntityType.purchase,
        entityId: purchaseId,
        previousValue: 'Total: ${purchase.total}',
      );
    });
  }

  Future<void> _requireProducts(List<LineItemInput> items) async {
    for (final item in items) {
      await _resolveVariant(item);
    }
  }

  Future<ProductVariant> _resolveVariant(LineItemInput item) async {
    final product = await (_db.select(_db.products)
          ..where((row) => row.id.equals(item.productId)))
        .getSingleOrNull();
    if (product == null) {
      throw RecordNotFoundException('Product', item.productId);
    }
    return _variants.resolveForProduct(product, variantId: item.variantId);
  }
}
