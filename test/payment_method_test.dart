import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/constants/enums.dart';

void main() {
  test('credit card is appended without changing stored legacy method indexes',
      () {
    expect(
      PaymentMethod.values.map((method) => method.name),
      ['cash', 'bank', 'other', 'creditCard'],
    );
    expect(
      PaymentMethod.values.map((method) => method.index),
      [0, 1, 2, 3],
    );
  });

  test('payment methods use consistent user-facing labels', () {
    expect(
      PaymentMethod.values.map((method) => method.label),
      ['Cash', 'Bank Transfer', 'Other', 'Credit Card'],
    );
  });
}
