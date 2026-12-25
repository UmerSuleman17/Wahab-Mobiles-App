import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';

class WhatsAppService {
  static const defaultReminderTemplate =
      'Hello [Customer Name], this is a payment reminder from [Business Name].\n'
      'Original sale amount: [Currency] [Sale Total]\n'
      'Amount received: [Currency] [Amount Paid]\n'
      'Remaining balance: [Currency] [Remaining Amount]\n'
      'Due date: [Due Date]\n'
      '[Business Contact]\n'
      'Please contact us regarding your payment. Thank you.';

  String generateReminderMessage({
    required String customerName,
    required String businessName,
    required String currency,
    required double saleTotal,
    required double amountReceived,
    required double remainingAmount,
    required DateTime? dueDate,
    String? businessPhone,
    String? template,
  }) {
    final dueText =
        dueDate == null ? 'Not set' : DateFormat.yMMMd().format(dueDate);
    final contact = businessPhone?.trim();
    final money = CurrencyFormatter(symbol: currency);
    final values = {
      '[Customer Name]': customerName,
      '[Business Name]': businessName,
      '[Currency]': currency,
      '[Sale Total]': money.formatWithoutSymbol(saleTotal),
      '[Amount Paid]': money.formatWithoutSymbol(amountReceived),
      '[Remaining Amount]': money.formatWithoutSymbol(remainingAmount),
      '[Due Date]': dueText,
      '[Business Contact]': contact == null || contact.isEmpty
          ? ''
          : 'Business contact: $contact',
    };
    final source = template?.trim().isNotEmpty == true
        ? template!.trim()
        : defaultReminderTemplate;
    return values.entries
        .fold<String>(
          source,
          (message, entry) => message.replaceAll(entry.key, entry.value),
        )
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .join('\n');
  }

  Future<bool> openWhatsApp(String phoneNumber, String message) async {
    final cleanPhone = phoneNumber.replaceAll(RegExp(r'\D'), '');
    if (cleanPhone.isEmpty) return false;
    final url = Uri.https('wa.me', '/$cleanPhone', {'text': message});
    if (await canLaunchUrl(url)) {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    }
    return false;
  }

  Future<bool> canLaunchWhatsApp() async {
    final url = Uri.parse('https://wa.me/');
    return await canLaunchUrl(url);
  }
}
