import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/errors/app_exception.dart';
import 'package:wm_app/data/models/models.dart';

/// Shared service-boundary checks for values that affect money and stock.
class TransactionInputValidator {
  TransactionInputValidator._();

  static double lineItemsSubtotal(List<LineItemInput> items) {
    if (items.isEmpty) {
      throw const ValidationException(
        'Transaction must contain at least one item',
      );
    }

    var subtotal = 0.0;
    for (final item in items) {
      if (item.productId.trim().isEmpty) {
        throw const ValidationException('Product is required for every item');
      }
      if (!item.quantity.isFinite || item.quantity <= 0) {
        throw const ValidationException(
            'Item quantities must be finite and greater than zero');
      }
      if (!item.unitPrice.isFinite || item.unitPrice <= 0) {
        throw const ValidationException(
            'Item prices must be finite and greater than zero');
      }

      final lineTotal = roundMoney(item.quantity * item.unitPrice);
      if (!lineTotal.isFinite || lineTotal <= 0) {
        throw const ValidationException(
          'Each item must have a positive total after currency rounding',
        );
      }
      subtotal += lineTotal;
      if (!subtotal.isFinite) {
        throw const ValidationException('Transaction total is too large');
      }
    }

    return roundMoney(subtotal);
  }

  static double discount({
    required double amount,
    required double subtotal,
  }) {
    if (!amount.isFinite || amount < 0) {
      throw const ValidationException(
        'Discount must be a finite amount of zero or more',
      );
    }
    final normalized = roundMoney(amount);
    if (!normalized.isFinite ||
        (amount > 0 && normalized == 0) ||
        normalized >= subtotal) {
      throw const ValidationException(
        'Discount must be less than the transaction subtotal',
      );
    }
    return normalized;
  }

  static double positiveAmount(double amount, String description) {
    if (!amount.isFinite || amount <= 0) {
      throw InvalidAmountException(
          '$description must be finite and greater than zero');
    }
    final normalized = roundMoney(amount);
    if (!normalized.isFinite || normalized <= 0) {
      throw InvalidAmountException(
        '$description must be at least one minor currency unit',
      );
    }
    return normalized;
  }

  static double nonNegativeAmount(double amount, String description) {
    if (!amount.isFinite || amount < 0) {
      throw InvalidAmountException(
          '$description must be finite and zero or greater');
    }
    final normalized = roundMoney(amount);
    if (!normalized.isFinite) {
      throw InvalidAmountException('$description is too large');
    }
    return normalized;
  }

  static double boundedPayment({
    required double amount,
    required double outstanding,
  }) {
    final normalized = nonNegativeAmount(amount, 'Payment amount');
    if (amount > 0 && normalized == 0) {
      throw const InvalidAmountException(
        'Payment amount must be at least one minor currency unit',
      );
    }
    if (normalized > outstanding) {
      throw OverpaymentException(
        outstanding: outstanding,
        payment: normalized,
      );
    }
    return normalized;
  }

  static void requiredId(String id, String entity) {
    if (id.trim().isEmpty) {
      throw ValidationException('$entity is required');
    }
  }
}
