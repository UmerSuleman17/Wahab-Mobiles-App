import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/inventory/presentation/product_variant_selector.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';

class SaleLineEntry {
  const SaleLineEntry({
    required this.input,
    required this.productName,
    required this.variantLabel,
  });

  final LineItemInput input;
  final String productName;
  final String variantLabel;

  double get total => roundMoney(input.quantity * input.unitPrice);
}

class SaleLineItemsEditor extends ConsumerStatefulWidget {
  const SaleLineItemsEditor({
    required this.lines,
    required this.onChanged,
    this.onScanProduct,
    this.initialProductId,
    this.initialVariantId,
    this.selectionRevision = 0,
    super.key,
  });

  final List<SaleLineEntry> lines;
  final ValueChanged<List<SaleLineEntry>> onChanged;
  final VoidCallback? onScanProduct;
  final String? initialProductId;
  final String? initialVariantId;
  final int selectionRevision;

  @override
  ConsumerState<SaleLineItemsEditor> createState() =>
      _SaleLineItemsEditorState();
}

class _SaleLineItemsEditorState extends ConsumerState<SaleLineItemsEditor> {
  final _quantityController = TextEditingController(text: '1');
  final _unitPriceController = TextEditingController();
  String? _productId;
  String? _variantId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _productId = widget.initialProductId;
    _variantId = widget.initialVariantId;
  }

  @override
  void didUpdateWidget(covariant SaleLineItemsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectionRevision != widget.selectionRevision) {
      _productId = widget.initialProductId;
      _variantId = widget.initialVariantId;
      _unitPriceController.clear();
      _errorMessage = null;
    }
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _unitPriceController.dispose();
    super.dispose();
  }

  void _addLine() {
    final product = readSelectedProduct(ref, _productId);
    if (product == null) {
      setState(() => _errorMessage = 'Select a product.');
      return;
    }

    final variant = readSelectedVariant(ref, product.id, _variantId);
    if (variant == null) {
      setState(() => _errorMessage = 'Select a variant.');
      return;
    }

    final quantity = double.tryParse(_quantityController.text.trim());
    if (quantity == null || !quantity.isFinite || quantity <= 0) {
      setState(
        () => _errorMessage = 'Enter a valid quantity greater than zero.',
      );
      return;
    }

    final enteredPrice = _unitPriceController.text.trim().isEmpty
        ? variant.sellingPrice
        : double.tryParse(_unitPriceController.text.trim());
    if (enteredPrice == null || !enteredPrice.isFinite || enteredPrice <= 0) {
      setState(
        () => _errorMessage = 'Enter a valid selling price greater than zero.',
      );
      return;
    }
    final unitPrice = roundMoney(enteredPrice);
    if (unitPrice <= 0) {
      setState(
        () => _errorMessage = 'Selling price must be at least PKR 0.01.',
      );
      return;
    }

    final lineTotal = roundMoney(quantity * unitPrice);
    if (!lineTotal.isFinite || lineTotal <= 0) {
      setState(
          () => _errorMessage = 'Sale line total must be greater than zero.');
      return;
    }

    widget.onChanged([
      ...widget.lines,
      SaleLineEntry(
        input: LineItemInput(
          productId: product.id,
          variantId: variant.id,
          quantity: quantity,
          unitPrice: unitPrice,
        ),
        productName: product.name,
        variantLabel: productVariantLabel(variant),
      ),
    ]);

    setState(() {
      _productId = null;
      _variantId = null;
      _quantityController.text = '1';
      _unitPriceController.clear();
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedVariant = readSelectedVariant(ref, _productId, _variantId);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Items', style: theme.textTheme.titleLarge),
            if (widget.onScanProduct != null)
              OutlinedButton.icon(
                key: const ValueKey('sale-scan-product'),
                onPressed: widget.onScanProduct,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan product'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (var index = 0; index < widget.lines.length; index++)
          _SaleLineTile(
            entry: widget.lines[index],
            removeKey: ValueKey('sale-line-remove-$index'),
            onRemove: () => widget.onChanged([
              for (var lineIndex = 0;
                  lineIndex < widget.lines.length;
                  lineIndex++)
                if (lineIndex != index) widget.lines[lineIndex],
            ]),
          ),
        ProductVariantSelector(
          productId: _productId,
          variantId: _variantId,
          stockLabel: 'Available stock',
          showPurchasePrice: false,
          onProductChanged: (value) => setState(() {
            _productId = value;
            _variantId = null;
            _unitPriceController.clear();
            _errorMessage = null;
          }),
          onVariantChanged: (value) => setState(() {
            _variantId = value;
            _unitPriceController.clear();
            _errorMessage = null;
          }),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('sale-line-quantity'),
          controller: _quantityController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Quantity *',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => _clearError(),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('sale-line-unit-price'),
          controller: _unitPriceController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Selling price (PKR) *',
            hintText: selectedVariant == null
                ? 'Defaults to the selected variant price'
                : 'Default: ${selectedVariant.sellingPrice.toStringAsFixed(2)}',
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => _clearError(),
        ),
        if (_errorMessage case final message?) ...[
          const SizedBox(height: 8),
          Text(
            message,
            key: const ValueKey('sale-line-error'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton.icon(
            key: const ValueKey('sale-add-line'),
            onPressed: _addLine,
            icon: const Icon(Icons.add),
            label: const Text('Add item'),
          ),
        ),
      ],
    );
  }

  void _clearError() {
    if (_errorMessage == null) return;
    setState(() => _errorMessage = null);
  }
}

class _SaleLineTile extends StatelessWidget {
  const _SaleLineTile({
    required this.entry,
    required this.removeKey,
    required this.onRemove,
  });

  final SaleLineEntry entry;
  final Key removeKey;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(entry.productName),
        subtitle: Text(
          '${entry.variantLabel}\n'
          '${_formatQuantity(entry.input.quantity)} × '
          'PKR ${entry.input.unitPrice.toStringAsFixed(2)}',
        ),
        isThreeLine: true,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('PKR ${entry.total.toStringAsFixed(2)}'),
            IconButton(
              key: removeKey,
              tooltip: 'Remove item',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatQuantity(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';
