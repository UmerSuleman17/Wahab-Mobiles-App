import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/features/reports/providers/report_providers.dart';
import 'package:wm_app/features/reports/presentation/customer_receivables_screen.dart';
import 'package:wm_app/services/report_service.dart';

class ReportDetailScreen extends ConsumerStatefulWidget {
  const ReportDetailScreen({super.key, required this.reportType});

  final String reportType;

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  final _currency = CurrencyFormatter();
  late DateTimeRange _range;

  @override
  void initState() {
    super.initState();
    final today = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(today.year, today.month),
      end: DateTime(today.year, today.month, today.day),
    );
  }

  ReportType? get _type => switch (widget.reportType) {
        'sales' => ReportType.dailySales,
        'purchases' => ReportType.dailyPurchases,
        'expenses' => ReportType.expenses,
        'cashflow' => ReportType.cashFlow,
        'inventory' => ReportType.inventoryMovement,
        'suppliers' => ReportType.supplierBalances,
        'customers' => ReportType.customerReceivables,
        'stock' => ReportType.stockSummary,
        _ => null,
      };

  String get _title => switch (_type) {
        ReportType.dailySales => 'Daily Sales',
        ReportType.dailyPurchases => 'Daily Purchases',
        ReportType.expenses => 'Expenses',
        ReportType.cashFlow => 'Cash Flow',
        ReportType.inventoryMovement => 'Inventory Movement',
        ReportType.supplierBalances => 'Supplier Balances',
        ReportType.customerReceivables => 'Customer Receivables',
        ReportType.stockSummary => 'Stock Summary',
        null => 'Report',
      };

  ReportQuery get _query {
    final type = _type;
    if (type == null) throw StateError('Unsupported report');
    return ReportQuery(
      type: type,
      start: DateTime(_range.start.year, _range.start.month, _range.start.day),
      end: DateTime(
        _range.end.year,
        _range.end.month,
        _range.end.day,
        23,
        59,
        59,
        999,
      ),
    );
  }

  Future<void> _selectRange() async {
    final today = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year, today.month, today.day),
      initialDateRange: _range,
    );
    if (selected != null && mounted) setState(() => _range = selected);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reportType == 'customers') {
      return const CustomerReceivablesScreen();
    }
    final type = _type;
    if (type == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Report')),
        body: const Center(child: Text('This report is not available.')),
      );
    }

    final query = _query;
    final report = ref.watch(reportDetailProvider(query));
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: report.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => _ReportError(
          onRetry: () => ref.invalidate(reportDetailProvider(query)),
        ),
        data: _buildReport,
      ),
    );
  }

  Widget _buildReport(ReportDetailData report) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (report.isCurrentSnapshot)
                  const Chip(
                    avatar: Icon(Icons.sync, size: 18),
                    label: Text('Current snapshot'),
                  )
                else
                  OutlinedButton.icon(
                    key: const ValueKey('report-date-range'),
                    onPressed: _selectRange,
                    icon: const Icon(Icons.date_range),
                    label: Text(_rangeLabel),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: report.metrics
                      .map((metric) => _MetricCard(
                            metric: metric,
                            currency: _currency,
                          ))
                      .toList(),
                ),
                const SizedBox(height: 20),
                Text('Details', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
          ),
        ),
        if (report.rows.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: Text('No saved records for this report.')),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _ReportRowTile(
                  row: report.rows[index],
                  currency: _currency,
                ),
                childCount: report.rows.length,
              ),
            ),
          ),
      ],
    );
  }

  String get _rangeLabel => '${DateFormat.MMMd().format(_range.start)} – '
      '${DateFormat.MMMd().format(_range.end)}';
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric, required this.currency});

  final ReportMetric metric;
  final CurrencyFormatter currency;

  @override
  Widget build(BuildContext context) {
    final value = metric.isCurrency
        ? currency.format(metric.value)
        : _formatCount(metric.value);
    return SizedBox(
      width: 164,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(metric.label, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Text(value, style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
        ),
      ),
    );
  }

  String _formatCount(double value) => value == value.truncateToDouble()
      ? value.toInt().toString()
      : currency.formatWithoutSymbol(value);
}

class _ReportRowTile extends StatelessWidget {
  const _ReportRowTile({required this.row, required this.currency});

  final ReportDetailRow row;
  final CurrencyFormatter currency;

  @override
  Widget build(BuildContext context) {
    final sign =
        row.amount < 0 ? '−' : (!row.isCurrency && row.amount > 0 ? '+' : '');
    final value = row.isCurrency
        ? '$sign${currency.format(row.amount.abs())}'
        : '$sign${currency.formatWithoutSymbol(row.amount.abs())}';
    return Card(
      child: ListTile(
        title: Text(row.description),
        subtitle: row.date == null
            ? null
            : Text(DateFormat.yMMMd().add_jm().format(row.date!)),
        trailing: Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: row.amount < 0 ? Theme.of(context).colorScheme.error : null,
          ),
        ),
      ),
    );
  }
}

class _ReportError extends StatelessWidget {
  const _ReportError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Report could not be loaded.'),
              const SizedBox(height: 8),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
}
