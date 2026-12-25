import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/data/repositories/sale_repository.dart';
import 'package:wm_app/data/repositories/product_variant_repository.dart';
import 'package:wm_app/services/transaction_input_validator.dart';
import 'package:wm_app/services/bank_account_payment_validator.dart';

class SaleService {
  SaleService(this._db);

  final AppDatabase _db;
  late final _ledger = Ledger(_db);
  late final _variants = ProductVariantRepository(_db);

  Future<String> createCashSale(
    List<LineItemInput> items,
    PaymentMethod method, {
    double discount = 0,
    String? notes,
    String? bankAccountId,
  }) async {
    final subtotal = TransactionInputValidator.lineItemsSubtotal(items);
    final normalizedDiscount = TransactionInputValidator.discount(
      amount: discount,
      subtotal: subtotal,
    );
    final total = roundMoney(subtotal - normalizedDiscount);

    return _db.transaction(() async {
      await validateBankAccountForPayment(
        database: _db,
        method: method,
        amount: total,
        bankAccountId: bankAccountId,
      );
      await _requireProducts(items);
      final now = DateTime.now();
      final saleId = IdGenerator.generate();
      final allowNegative = await _ledger.allowNegativeStock();

      // Create the transaction first so the receipt reference is valid.
      await _db.into(_db.sales).insert(
            SalesCompanion.insert(
              id: saleId,
              customerId: const Value.absent(),
              total: total,
              discount: Value(normalizedDiscount),
              amountReceived: Value(total),
              paymentMethod: method.index,
              bankAccountId: Value(bankAccountId),
              paymentStatus: PaymentStatus.paid.index,
              saleType: SaleType.cash.index,
              notes: Value(notes),
              createdAt: now,
            ),
          );

      final receipt = await _ledger.createReceipt(
        type: ReceiptType.sale,
        transactionId: saleId,
        total: total,
        at: now,
      );
      await (_db.update(_db.sales)..where((row) => row.id.equals(saleId)))
          .write(SalesCompanion(receiptId: Value(receipt.id)));

      // 3. Create Sale Items and Adjust Inventory
      for (final item in items) {
        final variant = await _resolveVariant(item);
        final itemId = IdGenerator.generate();
        final itemTotal = roundMoney(item.quantity * item.unitPrice);

        await _db.into(_db.saleItems).insert(
              SaleItemsCompanion.insert(
                id: itemId,
                saleId: saleId,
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
          delta: -item.quantity,
          type: StockTransactionType.stockOut,
          unitPrice: item.unitPrice,
          referenceId: saleId,
          reason: 'Cash sale #${receipt.receiptNumber}',
          allowNegative: allowNegative,
          at: now,
        );
      }

      // 4. Record Cash Drawer Entry if Cash
      if (method == PaymentMethod.cash && total > 0) {
        await _ledger.addCash(
          type: CashEntryType.cashSale,
          signedAmount: total,
          description: 'Cash sale #${receipt.receiptNumber}',
          referenceId: saleId,
          at: now,
        );
      }

      // 5. Audit Log
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.sale,
        entityId: saleId,
        newValue: 'Total: $total, Items: ${items.length}',
      );

      return saleId;
    });
  }

  Future<String> createCreditSale(
    List<LineItemInput> items,
    String customerId,
    double amountReceived,
    DateTime? dueDate, {
    PaymentMethod method = PaymentMethod.cash,
    double discount = 0,
    String? notes,
    String? bankAccountId,
  }) async {
    TransactionInputValidator.requiredId(customerId, 'Customer');
    final subtotal = TransactionInputValidator.lineItemsSubtotal(items);
    final normalizedDiscount = TransactionInputValidator.discount(
      amount: discount,
      subtotal: subtotal,
    );
    final total = roundMoney(subtotal - normalizedDiscount);
    final normalizedAmountReceived = TransactionInputValidator.boundedPayment(
      amount: amountReceived,
      outstanding: total,
    );

    return _db.transaction(() async {
      await validateBankAccountForPayment(
        database: _db,
        method: method,
        amount: normalizedAmountReceived,
        bankAccountId: bankAccountId,
      );
      final customer = await (_db.select(_db.customers)
            ..where((row) => row.id.equals(customerId)))
          .getSingleOrNull();
      if (customer == null) {
        throw RecordNotFoundException('Customer', customerId);
      }
      await _requireProducts(items);
      final now = DateTime.now();
      final saleId = IdGenerator.generate();
      final allowNegative = await _ledger.allowNegativeStock();

      final PaymentStatus status;
      if (normalizedAmountReceived >= total) {
        status = PaymentStatus.paid;
      } else if (normalizedAmountReceived > 0) {
        status = PaymentStatus.partiallyPaid;
      } else {
        status = PaymentStatus.pending;
      }

      // Create the transaction first so the receipt reference is valid.
      await _db.into(_db.sales).insert(
            SalesCompanion.insert(
              id: saleId,
              customerId: Value(customerId),
              total: total,
              discount: Value(normalizedDiscount),
              amountReceived: Value(normalizedAmountReceived),
              paymentMethod: method.index,
              paymentStatus: status.index,
              saleType: SaleType.credit.index,
              dueDate: Value(dueDate),
              notes: Value(notes),
              createdAt: now,
            ),
          );

      final receipt = await _ledger.createReceipt(
        type: ReceiptType.sale,
        transactionId: saleId,
        total: total,
        at: now,
      );
      await (_db.update(_db.sales)..where((row) => row.id.equals(saleId)))
          .write(SalesCompanion(receiptId: Value(receipt.id)));

      // 3. Create Sale Items and Adjust Inventory
      for (final item in items) {
        final variant = await _resolveVariant(item);
        final itemId = IdGenerator.generate();
        final itemTotal = roundMoney(item.quantity * item.unitPrice);

        await _db.into(_db.saleItems).insert(
              SaleItemsCompanion.insert(
                id: itemId,
                saleId: saleId,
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
          delta: -item.quantity,
          type: StockTransactionType.stockOut,
          unitPrice: item.unitPrice,
          referenceId: saleId,
          reason: 'Credit sale #${receipt.receiptNumber}',
          allowNegative: allowNegative,
          at: now,
        );
      }

      // 4. Record Cash and Payment Record if Down Payment made
      if (normalizedAmountReceived > 0) {
        final paymentId = IdGenerator.generate();
        await _db.into(_db.customerPayments).insert(
              CustomerPaymentsCompanion.insert(
                id: paymentId,
                customerId: customerId,
                saleId: Value(saleId),
                amount: normalizedAmountReceived,
                paymentMethod: method.index,
                bankAccountId: Value(bankAccountId),
                notes: Value('Down payment for sale #${receipt.receiptNumber}'),
                createdAt: now,
              ),
            );
        final paymentReceipt = await _ledger.createReceipt(
          type: ReceiptType.customerPayment,
          transactionId: paymentId,
          total: normalizedAmountReceived,
          at: now,
        );
        await (_db.update(_db.customerPayments)
              ..where((row) => row.id.equals(paymentId)))
            .write(CustomerPaymentsCompanion(
          notes: Value(
            'Down payment for sale #${receipt.receiptNumber}; '
            'receipt #${paymentReceipt.receiptNumber}',
          ),
        ));

        if (method == PaymentMethod.cash) {
          await _ledger.addCash(
            type: CashEntryType.customerPayment,
            signedAmount: normalizedAmountReceived,
            description:
                'Credit sale down payment #${paymentReceipt.receiptNumber}',
            referenceId: paymentId,
            at: now,
          );
        }
      }

      // 5. Audit Log
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.sale,
        entityId: saleId,
        newValue: 'Total: $total, AmountReceived: $normalizedAmountReceived',
      );

      return saleId;
    });
  }

  Future<void> voidSale(String saleId) async {
    await _db.transaction(() async {
      final sale = await (_db.select(_db.sales)
            ..where((t) => t.id.equals(saleId)))
          .getSingleOrNull();
      if (sale == null) throw RecordNotFoundException('Sale', saleId);
      if (sale.isVoided) return;

      // 1. Mark Sale Voided
      await (_db.update(_db.sales)..where((t) => t.id.equals(saleId))).write(
        const SalesCompanion(
          isVoided: Value(true),
        ),
      );

      // 2. Reverse Stock
      final items = await (_db.select(_db.saleItems)
            ..where((t) => t.saleId.equals(saleId)))
          .get();

      for (final item in items) {
        await _ledger.moveStock(
          productId: item.productId,
          variantId: item.variantId,
          delta: item.quantity,
          type: StockTransactionType.saleReturn,
          unitPrice: item.unitPrice,
          referenceId: saleId,
          reason: 'Voided sale #$saleId',
          allowNegative: true,
        );
      }

      // 3. Reverse Cash
      final linkedPayments = await (_db.select(_db.customerPayments)
            ..where((t) => t.saleId.equals(saleId)))
          .get();
      await (_db.update(_db.customerPayments)
            ..where((t) => t.saleId.equals(saleId) & t.isVoided.equals(false)))
          .write(const CustomerPaymentsCompanion(isVoided: Value(true)));
      await _ledger.reverseCash(
        referenceIds: [saleId, ...linkedPayments.map((payment) => payment.id)],
        description: 'Reversal for voided sale #$saleId',
        reversalReferenceId: saleId,
      );

      // 4. Audit Log
      await _ledger.audit(
        action: AuditAction.void_,
        entityType: AuditEntityType.sale,
        entityId: saleId,
        previousValue: 'Total: ${sale.total}',
      );
    });
  }

  Future<SaleDetail> getSaleDetail(String saleId) {
    return SaleRepository(_db).getSaleDetail(saleId);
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
