import 'package:drift/drift.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/core/utils/id_generator.dart';
import 'package:wm_app/services/transaction_input_validator.dart';
import 'package:wm_app/services/bank_account_payment_validator.dart';

class CustomerPaymentService {
  CustomerPaymentService(this._db);

  final AppDatabase _db;
  late final _ledger = Ledger(_db);

  Future<String> recordPayment(
    String customerId,
    String? saleId,
    double amount,
    PaymentMethod method, {
    String? reference,
    String? notes,
    String? bankAccountId,
  }) async {
    TransactionInputValidator.requiredId(customerId, 'Customer');
    if (saleId == null) {
      throw const ValidationException(
        'Customer payments must be allocated to a credit sale',
      );
    }
    TransactionInputValidator.requiredId(saleId, 'Sale');
    final normalizedAmount =
        TransactionInputValidator.positiveAmount(amount, 'Payment amount');

    return _db.transaction(() async {
      await validateBankAccountForPayment(
        database: _db,
        method: method,
        amount: normalizedAmount,
        bankAccountId: bankAccountId,
      );
      final customer = await (_db.select(_db.customers)
            ..where((row) => row.id.equals(customerId)))
          .getSingleOrNull();
      if (customer == null) {
        throw RecordNotFoundException('Customer', customerId);
      }
      final sale = await (_db.select(_db.sales)
            ..where((row) => row.id.equals(saleId)))
          .getSingleOrNull();
      if (sale == null) throw RecordNotFoundException('Sale', saleId);
      if (sale.isVoided ||
          sale.saleType != SaleType.credit.index ||
          sale.customerId != customerId) {
        throw const ValidationException(
          'Payment must belong to an active credit sale for this customer',
        );
      }
      final outstanding = roundMoney(sale.total - sale.amountReceived);
      if (outstanding <= 0) {
        throw OverpaymentException(
          outstanding: 0,
          payment: normalizedAmount,
        );
      }
      if (normalizedAmount > outstanding) {
        throw OverpaymentException(
          outstanding: outstanding,
          payment: normalizedAmount,
        );
      }

      final now = DateTime.now();
      final paymentId = IdGenerator.generate();

      // Insert the transaction first so the receipt reference is valid.
      await _db.into(_db.customerPayments).insert(
            CustomerPaymentsCompanion.insert(
              id: paymentId,
              customerId: customerId,
              saleId: Value(saleId),
              amount: normalizedAmount,
              paymentMethod: method.index,
              bankAccountId: Value(bankAccountId),
              reference: Value(reference),
              notes: Value(notes),
              createdAt: now,
            ),
          );

      final receipt = await _ledger.createReceipt(
        type: ReceiptType.customerPayment,
        transactionId: paymentId,
        total: normalizedAmount,
        at: now,
      );

      // 3. Update the linked credit sale's balance and status.
      final newReceived = roundMoney(sale.amountReceived + normalizedAmount);
      final newStatus = newReceived >= (sale.total - 0.009)
          ? PaymentStatus.paid
          : PaymentStatus.partiallyPaid;
      await (_db.update(_db.sales)..where((t) => t.id.equals(saleId))).write(
        SalesCompanion(
          amountReceived: Value(newReceived),
          paymentStatus: Value(newStatus.index),
        ),
      );

      // 4. Record Cash Inflow if Cash
      if (method == PaymentMethod.cash) {
        await _ledger.addCash(
          type: CashEntryType.customerPayment,
          signedAmount: normalizedAmount,
          description:
              'Customer payment #${receipt.receiptNumber} ${reference ?? ''}'
                  .trim(),
          referenceId: paymentId,
          at: now,
        );
      }

      // 5. Audit Log
      await _ledger.audit(
        action: AuditAction.create,
        entityType: AuditEntityType.customerPayment,
        entityId: paymentId,
        newValue:
            'Amount: $normalizedAmount, Customer: $customerId, Sale: $saleId',
      );

      return paymentId;
    });
  }

  Future<void> voidPayment(String paymentId) async {
    TransactionInputValidator.requiredId(paymentId, 'Customer payment');

    await _db.transaction(() async {
      final payment = await (_db.select(_db.customerPayments)
            ..where((row) => row.id.equals(paymentId)))
          .getSingleOrNull();
      if (payment == null) {
        throw RecordNotFoundException('CustomerPayment', paymentId);
      }
      if (payment.isVoided) return;
      if (payment.saleId == null) {
        throw const ValidationException(
          'Customer payment is not linked to a credit sale',
        );
      }

      final sale = await (_db.select(_db.sales)
            ..where((row) => row.id.equals(payment.saleId!)))
          .getSingleOrNull();
      if (sale == null) {
        throw RecordNotFoundException('Sale', payment.saleId!);
      }
      if (sale.isVoided ||
          sale.saleType != SaleType.credit.index ||
          sale.customerId != payment.customerId) {
        throw const ValidationException(
          'Payment must belong to an active credit sale for this customer',
        );
      }
      final normalizedPaymentAmount = roundMoney(payment.amount);
      if (payment.amount <= 0 ||
          !payment.amount.isFinite ||
          sale.amountReceived + 0.009 < normalizedPaymentAmount) {
        throw const ValidationException(
          'Customer payment does not match the sale balance',
        );
      }

      final newReceived = roundMoney(
        (sale.amountReceived - normalizedPaymentAmount)
            .clamp(0.0, double.infinity)
            .toDouble(),
      );
      final newStatus = newReceived <= 0
          ? PaymentStatus.pending
          : newReceived >= (sale.total - 0.009)
              ? PaymentStatus.paid
              : PaymentStatus.partiallyPaid;

      await (_db.update(_db.customerPayments)
            ..where((row) => row.id.equals(paymentId)))
          .write(const CustomerPaymentsCompanion(isVoided: Value(true)));
      await (_db.update(_db.sales)..where((row) => row.id.equals(sale.id)))
          .write(
        SalesCompanion(
          amountReceived: Value(newReceived),
          paymentStatus: Value(newStatus.index),
        ),
      );

      final cashReferenceIds = <String>[paymentId];
      if (payment.paymentMethod == PaymentMethod.cash.index &&
          payment.notes?.startsWith('Down payment for sale #') == true) {
        // Older releases linked the initial down-payment cash row to the sale.
        final paymentCash = await (_db.select(_db.cashEntries)
              ..where((row) => row.referenceId.equals(paymentId)))
            .get();
        if (paymentCash.isEmpty) cashReferenceIds.add(sale.id);
      }
      await _ledger.reverseCash(
        referenceIds: cashReferenceIds,
        description: 'Reversal for voided customer payment #$paymentId',
        reversalReferenceId: paymentId,
      );

      await _ledger.audit(
        action: AuditAction.void_,
        entityType: AuditEntityType.customerPayment,
        entityId: paymentId,
        previousValue: 'Amount: ${payment.amount}, Sale: ${sale.id}',
      );
    });
  }

  Future<double> getCustomerBalance(String customerId) async {
    final totalExpr = _db.sales.total.sum();
    final receivedExpr = _db.sales.amountReceived.sum();

    final row = await (_db.selectOnly(_db.sales)
          ..addColumns([totalExpr, receivedExpr])
          ..where(_db.sales.customerId.equals(customerId) &
              _db.sales.isVoided.equals(false)))
        .getSingle();

    final total = row.read(totalExpr) ?? 0.0;
    final received = row.read(receivedExpr) ?? 0.0;

    return roundMoney(total - received);
  }

  Future<List<Sale>> getOverdueReceivables() async {
    final now = DateTime.now();
    final sales = await (_db.select(_db.sales)
          ..where((t) =>
              t.saleType.equals(SaleType.credit.index) &
              t.isVoided.equals(false) &
              t.dueDate.isNotNull() &
              t.dueDate.isSmallerThanValue(now))
          ..orderBy([(t) => OrderingTerm.asc(t.dueDate)]))
        .get();

    return sales.where((s) => (s.total - s.amountReceived) > 0.009).toList();
  }
}
