import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/utils/currency_formatter.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/cash/providers/cash_providers.dart';
import 'package:wm_app/core/providers/service_providers.dart';

class CashCloseScreen extends ConsumerStatefulWidget {
  const CashCloseScreen({super.key, this.date});

  final DateTime? date;

  @override
  ConsumerState<CashCloseScreen> createState() => _CashCloseScreenState();
}

class _CashCloseScreenState extends ConsumerState<CashCloseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _actualAmountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _currency = CurrencyFormatter();
  bool _saving = false;
  String? _loadedClosingId;

  DateTime get _date {
    final date = widget.date ?? DateTime.now();
    return DateTime(date.year, date.month, date.day);
  }

  @override
  void dispose() {
    _actualAmountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveClose() async {
    if (!_formKey.currentState!.validate()) return;
    final actual = double.parse(_actualAmountCtrl.text.trim());
    setState(() => _saving = true);
    try {
      await ref.read(cashServiceProvider).closeDay(
            _date,
            actual,
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      ref.invalidate(dailyCashSummaryProvider(_date));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cash close saved.')),
      );
      if (context.canPop()) context.pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cash close could not be saved. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(dailyCashSummaryProvider(_date));

    return Scaffold(
      appBar: AppBar(title: const Text('Close Day')),
      body: summary.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Cash summary could not be loaded.'),
              TextButton(
                onPressed: () =>
                    ref.invalidate(dailyCashSummaryProvider(_date)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: _buildForm,
      ),
    );
  }

  Widget _buildForm(DailyCashSummary summary) {
    final closing = summary.closing;
    if (closing != null && _loadedClosingId != closing.id) {
      _actualAmountCtrl.text = closing.actualClosing.toStringAsFixed(2);
      _notesCtrl.text = closing.notes ?? '';
      _loadedClosingId = closing.id;
    }
    final actual = double.tryParse(_actualAmountCtrl.text.trim());
    final difference = actual == null ? null : actual - summary.expectedClosing;

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            DateFormat.yMMMMd().format(_date),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text('Expected Closing Balance'),
                  const SizedBox(height: 6),
                  Text(
                    _currency.format(summary.expectedClosing),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (closing != null) ...[
                    const SizedBox(height: 8),
                    const Text(
                        'This day already has a cash close. Saving updates it.'),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          TextFormField(
            key: const ValueKey('cash-close-actual'),
            controller: _actualAmountCtrl,
            decoration: const InputDecoration(
              labelText: 'Actual Cash in Drawer *',
              prefixText: 'PKR ',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Enter the counted cash amount.';
              }
              final amount = double.tryParse(value.trim());
              if (amount == null || !amount.isFinite || amount < 0) {
                return 'Enter a valid nonnegative amount.';
              }
              return null;
            },
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Difference'),
              Text(
                difference == null
                    ? '—'
                    : '${difference == 0 ? '' : difference > 0 ? '+' : '−'}${_currency.format(difference.abs())}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: difference == null || difference == 0
                      ? Colors.green
                      : Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('cash-close-notes'),
            controller: _notesCtrl,
            decoration: const InputDecoration(
              labelText: 'Notes',
              hintText: 'Optional reason for a difference',
            ),
            maxLines: 3,
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('confirm-cash-close'),
            onPressed: _saving ? null : _saveClose,
            child: Text(
              _saving
                  ? 'Saving…'
                  : closing == null
                      ? 'Confirm Cash Close'
                      : 'Update Cash Close',
            ),
          ),
        ],
      ),
    );
  }
}
