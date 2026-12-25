import 'package:flutter/material.dart';
import 'package:wm_app/core/constants/enums.dart';

class PaymentMethodSelector extends StatelessWidget {
  const PaymentMethodSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.fieldKey,
  });

  final PaymentMethod value;
  final ValueChanged<PaymentMethod?> onChanged;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<PaymentMethod>(
      key: fieldKey,
      value: value,
      decoration: const InputDecoration(
        labelText: 'Payment method',
        border: OutlineInputBorder(),
      ),
      items: PaymentMethod.values
          .map(
            (method) => DropdownMenuItem<PaymentMethod>(
              value: method,
              child: Text(method.label),
            ),
          )
          .toList(growable: false),
      onChanged: onChanged,
    );
  }
}
