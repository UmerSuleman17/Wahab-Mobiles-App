import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/customers/providers/customer_providers.dart';
import 'package:wm_app/features/settings/providers/whatsapp_settings_provider.dart';

class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(customerOverviewProvider(customerId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Details'),
        actions: [
          IconButton(
            key: const ValueKey('edit-customer'),
            tooltip: 'Edit customer',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              await context.push('/customers/$customerId/edit');
              if (!context.mounted) return;
              ref.invalidate(customerOverviewProvider(customerId));
              ref.invalidate(customerAccountsProvider);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: overview.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Could not load customer.'),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(customerOverviewProvider(customerId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (data) {
            final customer = data.account.customer;
            final currency = CurrencyFormatter(
              symbol: data.business?.currency ?? 'PKR',
            );
            final creditSales = data.sales
                .where((sale) => sale.saleType == SaleType.credit.index)
                .toList(growable: false);

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      radius: 28,
                      child: Icon(Icons.person_outline, size: 28),
                    ),
                    title: Text(
                      customer.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    subtitle: Text(
                      [
                        customer.phone ?? 'No phone number',
                        if (customer.address?.isNotEmpty ?? false)
                          customer.address!,
                        if (customer.notes?.isNotEmpty ?? false)
                          customer.notes!,
                      ].join('\n'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        label: 'Outstanding balance',
                        value: currency.format(data.account.outstanding),
                        color: data.account.outstanding > 0.009
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        label: 'Overdue',
                        value: currency.format(data.account.overdueAmount),
                        color: data.account.overdueAmount > 0.009
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        label: 'Total purchases',
                        value: currency.format(data.account.totalPurchases),
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        label: 'Amount paid',
                        value: currency.format(data.account.totalPaid),
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const ValueKey('record-customer-payment'),
                  onPressed: data.account.outstanding > 0.009
                      ? () async {
                          await context.push('/customers/$customerId/pay');
                          if (!context.mounted) return;
                          ref.invalidate(customerOverviewProvider(customerId));
                          ref.invalidate(customerAccountsProvider);
                        }
                      : null,
                  icon: const Icon(Icons.payment),
                  label: const Text('Record Payment'),
                ),
                const SizedBox(height: 20),
                Text('Credit Sales',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (creditSales.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: Text('No credit sales yet.')),
                  )
                else
                  ...creditSales.map((sale) {
                    final outstanding =
                        roundMoney(sale.total - sale.amountReceived);
                    final status = _saleStatus(sale);
                    final reference = sale.receiptId ?? sale.id;
                    final dueDate = sale.dueDate == null
                        ? 'No due date'
                        : 'Due ${DateFormat.yMMMd().format(sale.dueDate!)}';

                    return Card(
                      child: ListTile(
                        key: ValueKey('credit-sale-row-${sale.id}'),
                        title: Text(reference),
                        subtitle: Text(
                          'Total ${currency.format(sale.total)} · '
                          'Paid ${currency.format(sale.amountReceived)} · '
                          'Remaining ${currency.format(outstanding)}\n'
                          '$dueDate · $status',
                        ),
                        isThreeLine: true,
                        trailing: !sale.isVoided && outstanding > 0.009
                            ? IconButton(
                                key: ValueKey('send-reminder-${sale.id}'),
                                tooltip: 'Send WhatsApp reminder',
                                icon: const Icon(Icons.message_outlined),
                                onPressed: () => _sendReminder(
                                  context,
                                  ref,
                                  data,
                                  sale,
                                  outstanding,
                                ),
                              )
                            : Text(status),
                      ),
                    );
                  }),
                const SizedBox(height: 20),
                Text('Payment History',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (data.payments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: Text('No payments recorded yet.')),
                  )
                else
                  ...data.payments.map((payment) {
                    final method = payment.paymentMethod >= 0 &&
                            payment.paymentMethod < PaymentMethod.values.length
                        ? PaymentMethod.values[payment.paymentMethod].label
                        : 'Unknown method';
                    final details = [
                      DateFormat.yMMMd().format(payment.createdAt),
                      method,
                      if (payment.reference?.isNotEmpty ?? false)
                        payment.reference!,
                      if (payment.notes?.isNotEmpty ?? false) payment.notes!,
                    ].join(' · ');

                    return Card(
                      child: ListTile(
                        key: ValueKey('customer-payment-row-${payment.id}'),
                        leading: Icon(
                          payment.isVoided
                              ? Icons.cancel_outlined
                              : Icons.check_circle_outline,
                          color: payment.isVoided
                              ? Theme.of(context).colorScheme.error
                              : Theme.of(context).colorScheme.primary,
                        ),
                        title: Text(currency.format(payment.amount)),
                        subtitle: Text(details),
                        trailing:
                            payment.isVoided ? const Text('Voided') : null,
                      ),
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _sendReminder(
    BuildContext context,
    WidgetRef ref,
    CustomerOverview overview,
    Sale sale,
    double remainingAmount,
  ) async {
    final customer = overview.account.customer;
    final phone = customer.phone?.trim();
    if (phone == null || phone.isEmpty) {
      _showMessage(context, 'Add a phone number to this customer first.');
      return;
    }

    final business = overview.business;
    final whatsApp = ref.read(whatsAppServiceProvider);
    late final String template;
    try {
      template = await ref.read(whatsappReminderTemplateProvider.future);
    } on Object {
      if (context.mounted) {
        _showMessage(context, 'Could not load the reminder message.');
      }
      return;
    }
    final message = whatsApp.generateReminderMessage(
      customerName: customer.name,
      businessName: business?.name ?? 'the business',
      currency: business?.currency ?? 'PKR',
      saleTotal: sale.total,
      amountReceived: sale.amountReceived,
      remainingAmount: remainingAmount,
      dueDate: sale.dueDate,
      businessPhone: business?.phone,
      template: template,
    );
    try {
      final opened = await whatsApp.openWhatsApp(phone, message);
      if (!context.mounted) return;
      _showMessage(
        context,
        opened
            ? 'WhatsApp opened. Review and send the reminder there.'
            : 'Could not open WhatsApp. Check the number or app.',
      );
    } on Object {
      if (context.mounted) {
        _showMessage(
            context, 'Could not open WhatsApp. Check the number or app.');
      }
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _saleStatus(Sale sale) {
    if (sale.isVoided) return 'Voided';
    return switch (effectiveSaleStatus(sale)) {
      PaymentStatus.paid => 'Paid',
      PaymentStatus.partiallyPaid => 'Partially paid',
      PaymentStatus.pending => 'Pending',
      PaymentStatus.overdue => 'Overdue',
    };
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 6),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
        ),
      );
}
