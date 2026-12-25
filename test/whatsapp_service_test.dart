import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/services/whatsapp_service.dart';

void main() {
  test('custom reminder templates replace saved business and sale values', () {
    final message = WhatsAppService().generateReminderMessage(
      customerName: 'Ayesha',
      businessName: 'Wahab Mobiles',
      currency: 'PKR',
      saleTotal: 100000,
      amountReceived: 40000,
      remainingAmount: 60000,
      dueDate: DateTime(2026, 12, 1),
      businessPhone: '03001234567',
      template: 'Hello [Customer Name] from [Business Name]: '
          '[Currency] [Remaining Amount] due [Due Date]. [Business Contact]',
    );

    expect(message, contains('Hello Ayesha from Wahab Mobiles'));
    expect(message, contains('PKR 60,000.00 due'));
    expect(message, isNot(contains('PKR PKR')));
    expect(message, contains('Business contact: 03001234567'));
    expect(message, isNot(contains('[Customer Name]')));
  });
}
