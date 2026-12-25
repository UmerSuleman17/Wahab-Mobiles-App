import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/features/customers/providers/customer_providers.dart';
import 'package:wm_app/features/reports/providers/report_providers.dart';
import 'package:wm_app/services/report_service.dart';

class CustomerReceivablesScreen extends ConsumerStatefulWidget {
  const CustomerReceivablesScreen({super.key});

  @override
  ConsumerState<CustomerReceivablesScreen> createState() =>
      _CustomerReceivablesScreenState();
}

class _CustomerReceivablesScreenState
    extends ConsumerState<CustomerReceivablesScreen> {
  ReceivableStatus? _status;
  DateTimeRange? _dateRange;

  Future<void> _selectDateRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: today,
      initialDateRange: _dateRange ??
          DateTimeRange(start: DateTime(today.year, today.month), end: today),
    );
    if (selected != null && mounted) setState(() => _dateRange = selected);
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(receivableSalesProvider);
    final currency = CurrencyFormatter(
      symbol: ref.watch(customerCurrencyProvider).valueOrNull ?? 'PKR',
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Customer Receivables')),
      body: rows.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load customer receivables.'),
              TextButton(
                onPressed: () => ref.invalidate(receivableSalesProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (records) => _buildRows(context, records, currency),
      ),
    );
  }

  Widget _buildRows(
    BuildContext context,
    List<ReceivableSaleData> records,
    CurrencyFormatter currency,
  ) {
    final open = records.where((row) => row.remaining > 0.009);
    final total = open.fold<double>(0, (sum, row) => sum + row.remaining);
    final filtered = records.where((row) {
      if (_status != null && row.status != _status) return false;
      if (_dateRange case final range?) {
        final start =
            DateTime(range.start.year, range.start.month, range.start.day);
        final end = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
          23,
          59,
          59,
          999,
        );
        if (row.sale.createdAt.isBefore(start) ||
            row.sale.createdAt.isAfter(end)) {
          return false;
        }
      }
      return true;
    }).toList(growable: false);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Total outstanding',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                    currency.format(total),
                    key: const ValueKey('receivables-total'),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text('${open.length} open credit sales'),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('receivables-date-filter'),
                onPressed: _selectDateRange,
                icon: const Icon(Icons.date_range),
                label: Text(_dateRange == null
                    ? 'Sale date range'
                    : '${DateFormat.MMMd().format(_dateRange!.start)} – '
                        '${DateFormat.MMMd().format(_dateRange!.end)}'),
              ),
              if (_dateRange != null)
                TextButton(
                  onPressed: () => setState(() => _dateRange = null),
                  child: const Text('Clear dates'),
                ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              _FilterChip(
                label: 'All',
                selected: _status == null,
                onSelected: () => setState(() => _status = null),
              ),
              for (final status in ReceivableStatus.values)
                _FilterChip(
                  label: status.label,
                  selected: _status == status,
                  onSelected: () => setState(() => _status = status),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(records.isEmpty
                      ? 'No credit sales yet.'
                      : 'No receivables match these filters.'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) => _ReceivableTile(
                    entry: filtered[index],
                    currency: currency,
                  ),
                ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => onSelected(),
        ),
      );
}

class _ReceivableTile extends StatelessWidget {
  const _ReceivableTile({required this.entry, required this.currency});

  final ReceivableSaleData entry;
  final CurrencyFormatter currency;

  @override
  Widget build(BuildContext context) {
    final sale = entry.sale;
    final color = switch (entry.status) {
      ReceivableStatus.overdue => Theme.of(context).colorScheme.error,
      ReceivableStatus.dueToday => Colors.orange.shade800,
      ReceivableStatus.paid => Colors.green.shade700,
      ReceivableStatus.pending => Theme.of(context).colorScheme.primary,
    };
    return Card(
      child: ListTile(
        key: ValueKey('receivable-${sale.id}'),
        onTap: sale.customerId == null
            ? null
            : () => context.push('/transactions/${sale.id}'),
        title: Text(entry.customerName),
        subtitle: Text(
          '${sale.receiptId ?? sale.id} · ${DateFormat.yMMMd().format(sale.createdAt)}\n'
          'Total ${currency.format(sale.total)} · Paid ${currency.format(sale.amountReceived)}\n'
          'Due ${sale.dueDate == null ? 'Not set' : DateFormat.yMMMd().format(sale.dueDate!)}',
        ),
        isThreeLine: true,
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              currency.format(entry.remaining),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(entry.status.label, style: TextStyle(color: color)),
          ],
        ),
      ),
    );
  }
}

extension on ReceivableStatus {
  String get label => switch (this) {
        ReceivableStatus.pending => 'Pending',
        ReceivableStatus.dueToday => 'Due today',
        ReceivableStatus.overdue => 'Overdue',
        ReceivableStatus.paid => 'Paid',
      };
}
