import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/cash/providers/cash_providers.dart';

class DailyCashScreen extends ConsumerStatefulWidget {
  const DailyCashScreen({super.key});

  @override
  ConsumerState<DailyCashScreen> createState() => _DailyCashScreenState();
}

class _DailyCashScreenState extends ConsumerState<DailyCashScreen> {
  DateTime _selectedDate = _day(DateTime.now());
  final _currency = CurrencyFormatter();

  Future<void> _selectDate() async {
    final now = _day(DateTime.now());
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (selected != null && mounted) {
      setState(() => _selectedDate = _day(selected));
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(dailyCashSummaryProvider(_selectedDate));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Cash'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month),
            tooltip: 'Choose date',
            onPressed: _selectDate,
          ),
        ],
      ),
      body: summary.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _CashLoadError(onRetry: () {
          ref.invalidate(dailyCashSummaryProvider(_selectedDate));
        }),
        data: (value) => _buildSummary(value),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: summary.maybeWhen(
          data: (value) => FilledButton.icon(
            key: const ValueKey('open-cash-close'),
            onPressed: () => context.push('/cash/close', extra: _selectedDate),
            icon: const Icon(Icons.point_of_sale),
            label: Text(value.isClosed ? 'View / Update Close' : 'Close Day'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
          orElse: () => const SizedBox.shrink(),
        ),
      ),
    );
  }

  Widget _buildSummary(DailyCashSummary summary) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          DateFormat.yMMMMd().format(_selectedDate),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _buildRow('Opening Balance', summary.openingBalance),
                const Divider(),
                _buildRow('Cash Sales (+)', summary.cashSales, positive: true),
                _buildRow(
                  'Customer Collections (+)',
                  summary.customerCollections,
                  positive: true,
                ),
                _buildRow('Other Income (+)', summary.otherIncome,
                    positive: true),
                const Divider(),
                _buildRow('Purchases (-)', summary.cashPurchases,
                    negative: true),
                _buildRow('Supplier Payments (-)', summary.supplierPayments,
                    negative: true),
                _buildRow('Expenses (-)', summary.expenses, negative: true),
                _buildRow('Withdrawals (-)', summary.withdrawals,
                    negative: true),
                _buildRow('Adjustments', summary.adjustments),
                const Divider(thickness: 2),
                _buildRow('Opening + Total Incoming', summary.totalIncoming,
                    positive: true),
                _buildRow('Total Outgoing Today', summary.totalOutgoing,
                    negative: true),
                _buildRow('Expected Closing', summary.expectedClosing,
                    isBold: true),
                if (summary.closing case final closing?) ...[
                  const Divider(),
                  _buildRow('Actual Cash Count', closing.actualClosing),
                  _buildRow('Difference', closing.difference,
                      signed: true,
                      color: closing.difference == 0
                          ? Colors.green
                          : Theme.of(context).colorScheme.error),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text('Cash Entries', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (summary.entries.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No cash entries for this day.'),
            ),
          )
        else
          ...summary.entries.map(_buildEntry),
      ],
    );
  }

  Widget _buildEntry(CashEntry entry) {
    final isInflow = entry.amount >= 0;
    final typeLabel =
        entry.type >= 0 && entry.type < CashEntryType.values.length
            ? _entryTypeLabel(CashEntryType.values[entry.type])
            : 'Cash entry';
    return Card(
      child: ListTile(
        leading: Icon(isInflow ? Icons.south_west : Icons.north_east),
        title: Text(entry.description.isEmpty ? typeLabel : entry.description),
        subtitle: Text(
          '${DateFormat.jm().format(entry.createdAt)} · $typeLabel',
        ),
        trailing: Text(
          '${isInflow ? '+' : '−'}${_currency.format(entry.amount.abs())}',
          style: TextStyle(
            color:
                isInflow ? Colors.green : Theme.of(context).colorScheme.error,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  String _entryTypeLabel(CashEntryType type) => switch (type) {
        CashEntryType.cashSale => 'Cash sale',
        CashEntryType.cashPurchase => 'Cash purchase',
        CashEntryType.supplierPayment => 'Supplier payment',
        CashEntryType.customerPayment => 'Customer collection',
        CashEntryType.expense => 'Expense',
        CashEntryType.cashWithdrawal => 'Cash withdrawal',
        CashEntryType.cashDeposit => 'Cash deposit',
        CashEntryType.otherIncome => 'Other income',
        CashEntryType.otherExpense => 'Other expense',
        CashEntryType.adjustment => 'Adjustment',
        CashEntryType.openingBalance => 'Opening balance',
      };

  Widget _buildRow(
    String label,
    double value, {
    bool positive = false,
    bool negative = false,
    bool signed = false,
    bool isBold = false,
    Color? color,
  }) {
    final displayed = negative || signed ? value.abs() : value;
    final prefix = signed && value != 0
        ? (value > 0 ? '+' : '−')
        : (negative ? '−' : (positive ? '+' : ''));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          Text(
            '$prefix${_currency.format(displayed)}',
            style: TextStyle(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color ??
                  (negative
                      ? Theme.of(context).colorScheme.error
                      : (positive ? Colors.green : null)),
            ),
          ),
        ],
      ),
    );
  }
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

class _CashLoadError extends StatelessWidget {
  const _CashLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Cash summary could not be loaded.'),
              const SizedBox(height: 8),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
}
