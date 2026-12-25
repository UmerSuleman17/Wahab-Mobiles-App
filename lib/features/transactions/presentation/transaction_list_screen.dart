import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/transactions/providers/transaction_history_providers.dart';

class TransactionListScreen extends ConsumerWidget {
  const TransactionListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(transactionFilterProvider);
    final history = ref.watch(transactionHistoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Transactions')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('transaction-search'),
                    onChanged: (query) =>
                        ref.read(transactionFilterProvider.notifier).state = ref
                            .read(transactionFilterProvider)
                            .copyWith(query: query),
                    decoration: const InputDecoration(
                      hintText: 'Search transactions',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Filter transactions',
                  onPressed: () => _showFilters(context, ref, filter),
                  icon: const Icon(Icons.filter_list),
                ),
              ],
            ),
          ),
          Expanded(
            child: history.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stackTrace) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 40),
                    const SizedBox(height: 8),
                    const Text('Could not load transactions'),
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(transactionHistoryProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (records) {
                if (records.isEmpty) {
                  return Center(
                    child: Text(
                      filter.isEmpty
                          ? 'No transactions yet'
                          : 'No matching transactions',
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: records.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _TransactionTile(
                    record: records[index],
                    onTap: () => context.push(
                      '/transactions/${Uri.encodeComponent(records[index].id)}',
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showFilters(
    BuildContext context,
    WidgetRef ref,
    TransactionFilter current,
  ) async {
    final filter = await showDialog<TransactionFilter>(
      context: context,
      builder: (_) => _TransactionFilterDialog(current: current),
    );
    if (filter != null) {
      ref.read(transactionFilterProvider.notifier).state = filter;
    }
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({required this.record, required this.onTap});

  final TransactionRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final details = <String>[
      if (record.subtitle?.isNotEmpty ?? false) record.subtitle!,
      DateFormat('dd MMM yyyy, hh:mm a').format(record.date),
      if (record.paymentMethod != null) record.paymentMethod!.label,
      if (record.status != null) _label(record.status!.name),
      if (record.isVoided) 'Voided',
    ];

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: CircleAvatar(
          child: Icon(_iconFor(record.type)),
        ),
        title: Text(record.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          details.join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          NumberFormat('#,##0.00').format(record.amount),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        onTap: onTap,
      ),
    );
  }

  IconData _iconFor(TransactionType type) => switch (type) {
        TransactionType.sale => Icons.point_of_sale_outlined,
        TransactionType.purchase => Icons.inventory_2_outlined,
        TransactionType.expense => Icons.receipt_long_outlined,
        TransactionType.supplierPayment => Icons.outbound_outlined,
        TransactionType.customerPayment => Icons.call_received_outlined,
        TransactionType.cashAdjustment => Icons.account_balance_wallet_outlined,
        TransactionType.stockAdjustment => Icons.swap_vert_outlined,
      };

  String _label(String value) =>
      value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';
}

class _TransactionFilterDialog extends ConsumerStatefulWidget {
  const _TransactionFilterDialog({required this.current});

  final TransactionFilter current;

  @override
  ConsumerState<_TransactionFilterDialog> createState() =>
      _TransactionFilterDialogState();
}

class _TransactionFilterDialogState
    extends ConsumerState<_TransactionFilterDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _minimumAmountController;
  late final TextEditingController _maximumAmountController;
  late String? _productId = widget.current.productId;
  late TransactionType? _type =
      widget.current.types.length == 1 ? widget.current.types.first : null;
  late PaymentStatus? _status = widget.current.status;
  late DateTimeRange? _dateRange = _toDateRange(widget.current);

  @override
  void initState() {
    super.initState();
    _minimumAmountController = TextEditingController(
      text: widget.current.minAmount?.toString() ?? '',
    );
    _maximumAmountController = TextEditingController(
      text: widget.current.maxAmount?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _minimumAmountController.dispose();
    _maximumAmountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productListProvider);
    return AlertDialog(
      title: const Text('Filter transactions'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              products.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(),
                ),
                error: (error, stackTrace) => Row(
                  children: [
                    const Expanded(child: Text('Could not load products')),
                    TextButton(
                      onPressed: () => ref.invalidate(productListProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
                data: _productDropdown,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<TransactionType?>(
                value: _type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: [
                  const DropdownMenuItem<TransactionType?>(
                    value: null,
                    child: Text('All types'),
                  ),
                  ...TransactionType.values.map(
                    (type) => DropdownMenuItem<TransactionType?>(
                      value: type,
                      child: Text(_label(type.name)),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _type = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<PaymentStatus?>(
                value: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: [
                  const DropdownMenuItem<PaymentStatus?>(
                    value: null,
                    child: Text('All statuses'),
                  ),
                  ...PaymentStatus.values.map(
                    (status) => DropdownMenuItem<PaymentStatus?>(
                      value: status,
                      child: Text(_label(status.name)),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _status = value),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _pickDateRange,
                icon: const Icon(Icons.date_range_outlined),
                label: Text(
                  _dateRange == null
                      ? 'Choose date range'
                      : '${DateFormat.yMMMd().format(_dateRange!.start)} – '
                          '${DateFormat.yMMMd().format(_dateRange!.end)}',
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const ValueKey('transaction-min-amount'),
                controller: _minimumAmountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Minimum amount',
                ),
                validator: _validateAmount,
                onChanged: (_) => _formKey.currentState?.validate(),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const ValueKey('transaction-max-amount'),
                controller: _maximumAmountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Maximum amount',
                ),
                validator: _validateMaximumAmount,
                onChanged: (_) => _formKey.currentState?.validate(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            TransactionFilter(query: widget.current.query),
          ),
          child: const Text('Clear'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final end = _dateRange?.end;
            Navigator.pop(
              context,
              widget.current.copyWith(
                types: _type == null ? {} : {_type!},
                status: () => _status,
                productId: () => _productId,
                start: () => _dateRange?.start,
                end: () => end == null
                    ? null
                    : DateTime(end.year, end.month, end.day, 23, 59, 59, 999),
                minAmount: () => _parseOptionalAmount(
                  _minimumAmountController.text,
                ),
                maxAmount: () => _parseOptionalAmount(
                  _maximumAmountController.text,
                ),
              ),
            );
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }

  Widget _productDropdown(List<Product> products) {
    final selectedProductExists = _productId == null ||
        products.any((product) => product.id == _productId);
    return DropdownButtonFormField<String?>(
      key: const ValueKey('transaction-product-filter'),
      value: _productId,
      decoration: const InputDecoration(labelText: 'Product'),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('All products'),
        ),
        if (!selectedProductExists)
          DropdownMenuItem<String?>(
            value: _productId,
            child: const Text('Selected product unavailable'),
          ),
        ...products.map(
          (product) => DropdownMenuItem<String?>(
            value: product.id,
            child: Text(product.name),
          ),
        ),
      ],
      onChanged: (value) => setState(() => _productId = value),
    );
  }

  String? _validateAmount(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final amount = double.tryParse(value.trim());
    if (amount == null || !amount.isFinite || amount < 0) {
      return 'Enter a finite amount at least 0.';
    }
    return null;
  }

  String? _validateMaximumAmount(String? value) {
    final amountError = _validateAmount(value);
    if (amountError != null) return amountError;
    final minimum = _parseOptionalAmount(_minimumAmountController.text);
    final maximum = _parseOptionalAmount(value ?? '');
    if (minimum != null && maximum != null && maximum < minimum) {
      return 'Maximum must be at least the minimum.';
    }
    return null;
  }

  double? _parseOptionalAmount(String value) {
    if (value.trim().isEmpty) return null;
    return double.parse(value.trim());
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: now,
      initialDateRange: _dateRange,
    );
    if (selected != null) setState(() => _dateRange = selected);
  }

  DateTimeRange? _toDateRange(TransactionFilter filter) {
    if (filter.start == null || filter.end == null) return null;
    return DateTimeRange(
      start: filter.start!,
      end: DateTime(filter.end!.year, filter.end!.month, filter.end!.day),
    );
  }

  String _label(String value) =>
      value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';
}
