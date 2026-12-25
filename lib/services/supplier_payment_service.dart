import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/services/transaction_input_validator.dart';
import 'package:wm_app/services/bank_account_payment_validator.dart';

class SupplierPaymentService {
  SupplierPaymentService(this._db);

  final AppDatabase _db;
  late final _ledger = Ledger(_db);

  Future<String> recordPayment(
    String supplierId,
    double amount,
    PaymentMethod method, {
    String? reference,
    String? notes,
    String? bankAccountId,
  }) async {
    TransactionInputValidator.requiredId(supplierId, 'Supplier');
    final normalizedAmount =
        TransactionInputValidator.positiveAmount(amount, 'Payment amount');

    return _db.transaction(() async {
      await validateBankAccountForPayment(
        database: _db,
        method: method,
        amount: normalizedAmount,
        bankAccountId: bankAccountId,
      );
      final supplier = await (_db.select(_db.suppliers)
            ..where((row) => row.id.equals(supplierId)))
          .getSingleOrNull();
      if (supplier == null) {
        throw RecordNotFoundException('Supplier', supplierId);
      }
      final balance = await getSupplierBalance(supplierId);
      final outstanding = balance > 0 ? balance : 0.0;
      if (normalizedAmount > outstanding) {
        throw OverpaymentException(
          outstanding: outstanding,
          payment: normalizedAmount,
        );
      }

      final now = DateTime.now();
      final paymentId = IdGenerator.generate();

      // Create the transaction first so the receipt reference is valid.
      await _db.into(_db.supplierPayments).insert(
            SupplierPaymentsCompanion.insert(
              id: paymentId,
              supplierId: supplierId,
              amount: normalizedAmount,
              paymentMethod: method.index,
              bankAccountId: Value(bankAccountId),
              reference: Value(reference),
              notes: Value(notes),
              createdAt: now,
            ),
          );

      final receipt = await _ledger.createReceipt(
        type: ReceiptType.supplierPayment,
        transactionId: paymentId,
        total: normalizedAmount,
        at: now,
      );

      // 3. Record Cash Outflow if Cash
      if (method == PaymentMethod.cash) {
        await _ledger.addCash(
          type: CashEntryType.supplierPayment,
          signedAmount: -normalizedAmount,
          description: 'Supplier payment #${receipt.receiptNumber}',
          referenceId: paymentId,
          at: now,
        );
      }

      // 4. Audit Log
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.supplierPayment,
        entityId: paymentId,
        newValue: 'Amount: $normalizedAmount, Supplier: $supplierId',
      );

      return paymentId;
    });
  }

  Future<void> voidPayment(String paymentId) async {
    await _db.transaction(() async {
      final payment = await (_db.select(_db.supplierPayments)
            ..where((t) => t.id.equals(paymentId)))
          .getSingleOrNull();
      if (payment == null) {
        throw RecordNotFoundException('SupplierPayment', paymentId);
      }
      if (payment.isVoided) return;

      // 1. Mark Voided
      await (_db.update(_db.supplierPayments)
            ..where((t) => t.id.equals(paymentId)))
          .write(
        const SupplierPaymentsCompanion(
          isVoided: Value(true),
        ),
      );

      // 2. Reverse Cash
      await _ledger.reverseCash(
        referenceIds: [paymentId],
        description: 'Reversal for voided supplier payment #$paymentId',
        reversalReferenceId: paymentId,
      );

      // 3. Audit Log
      await _ledger.audit(
        action: AuditAction.void_,
        entityType: AuditEntityType.supplierPayment,
        entityId: paymentId,
        previousValue: 'Amount: ${payment.amount}',
      );
    });
  }

  Future<double> getSupplierBalance(String supplierId) async {
    final purchasesTotalExpr = _db.purchases.total.sum();
    final purchasesPaidExpr = _db.purchases.amountPaid.sum();

    final purchaseRow = await (_db.selectOnly(_db.purchases)
          ..addColumns([purchasesTotalExpr, purchasesPaidExpr])
          ..where(_db.purchases.supplierId.equals(supplierId) &
              _db.purchases.isVoided.equals(false)))
        .getSingle();

    final totalPurchases = purchaseRow.read(purchasesTotalExpr) ?? 0.0;
    final paidAtPurchase = purchaseRow.read(purchasesPaidExpr) ?? 0.0;

    final paymentsSumExpr = _db.supplierPayments.amount.sum();
    final paymentRow = await (_db.selectOnly(_db.supplierPayments)
          ..addColumns([paymentsSumExpr])
          ..where(_db.supplierPayments.supplierId.equals(supplierId) &
              _db.supplierPayments.isVoided.equals(false)))
        .getSingle();

    final separatePayments = paymentRow.read(paymentsSumExpr) ?? 0.0;

    return roundMoney(totalPurchases - paidAtPurchase - separatePayments);
  }
}
