import 'package:flutter/material.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/core/database/app_database.dart';

class ProductVariantEditorResult {
  const ProductVariantEditorResult({
    required this.input,
    this.openingQuantity = 0,
  });

  final ProductVariantInput input;
  final double openingQuantity;
}

class ProductVariantEditorDialog extends StatefulWidget {
  const ProductVariantEditorDialog({
    super.key,
    required this.isMobilePhone,
    this.variant,
    required this.defaultPurchasePrice,
    required this.defaultSellingPrice,
    required this.defaultMinStock,
  });

  final bool isMobilePhone;
  final ProductVariant? variant;
  final double defaultPurchasePrice;
  final double defaultSellingPrice;
  final int defaultMinStock;

  @override
  State<ProductVariantEditorDialog> createState() =>
      _ProductVariantEditorDialogState();
}

class _ProductVariantEditorDialogState
    extends State<ProductVariantEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _ram = TextEditingController(text: widget.variant?.ram ?? '');
  late final _storage =
      TextEditingController(text: widget.variant?.storage ?? '');
  late final _color = TextEditingController(text: widget.variant?.color ?? '');
  late final _sku = TextEditingController(text: widget.variant?.sku ?? '');
  late final _barcode =
      TextEditingController(text: widget.variant?.barcode ?? '');
  late final _purchasePrice = TextEditingController(
    text: (widget.variant?.purchasePrice ?? widget.defaultPurchasePrice)
        .toString(),
  );
  late final _sellingPrice = TextEditingController(
    text:
        (widget.variant?.sellingPrice ?? widget.defaultSellingPrice).toString(),
  );
  late final _minimumStock = TextEditingController(
    text: (widget.variant?.minStock ?? widget.defaultMinStock).toString(),
  );
  late final _openingQuantity = TextEditingController(text: '0');

  bool get _isEditing => widget.variant != null;

  @override
  void dispose() {
    _ram.dispose();
    _storage.dispose();
    _color.dispose();
    _sku.dispose();
    _barcode.dispose();
    _purchasePrice.dispose();
    _sellingPrice.dispose();
    _minimumStock.dispose();
    _openingQuantity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const identityLabels = ('RAM', 'Storage / ROM', 'Color');
    return AlertDialog(
      title: Text(_isEditing ? 'Edit Variant' : 'Add Variant'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_isEditing)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Add at least one specification or identifier so this variant can be distinguished.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                if (widget.isMobilePhone) ...[
                  _textField(_ram, identityLabels.$1,
                      key: const ValueKey('variant-ram')),
                  _textField(_storage, identityLabels.$2,
                      key: const ValueKey('variant-storage')),
                  _textField(_color, identityLabels.$3,
                      key: const ValueKey('variant-color')),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Use a unique SKU or barcode to identify each General Product variant.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                _textField(
                  _sku,
                  'SKU',
                  key: const ValueKey('variant-sku'),
                  textCapitalization: TextCapitalization.characters,
                ),
                _textField(
                  _barcode,
                  'Barcode',
                  key: const ValueKey('variant-barcode'),
                  keyboardType: TextInputType.number,
                ),
                _numberField(
                  _purchasePrice,
                  'Purchase price',
                  key: const ValueKey('variant-purchase-price'),
                  decimal: true,
                ),
                _numberField(
                  _sellingPrice,
                  'Selling price',
                  key: const ValueKey('variant-selling-price'),
                  decimal: true,
                ),
                _numberField(
                  _minimumStock,
                  'Minimum stock',
                  key: const ValueKey('variant-min-stock'),
                ),
                if (!_isEditing)
                  _numberField(
                    _openingQuantity,
                    'Opening quantity',
                    key: const ValueKey('variant-opening-quantity'),
                    decimal: true,
                    helperText: 'Recorded in stock history when saved.',
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(_isEditing ? 'Save changes' : 'Add variant'),
        ),
      ],
    );
  }

  Widget _textField(
    TextEditingController controller,
    String label, {
    required Key key,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: key,
          controller: controller,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          decoration: InputDecoration(labelText: label),
        ),
      );

  Widget _numberField(
    TextEditingController controller,
    String label, {
    required Key key,
    bool decimal = false,
    String? helperText,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: key,
          controller: controller,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          decoration: InputDecoration(labelText: label, helperText: helperText),
          validator: (value) {
            final number = decimal
                ? double.tryParse(value?.trim() ?? '')
                : int.tryParse(value?.trim() ?? '')?.toDouble();
            if (number == null || !number.isFinite || number < 0) {
              return '$label must be zero or greater';
            }
            return null;
          },
        ),
      );

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final hasIdentifier = [
      _ram.text,
      _storage.text,
      _color.text,
      _sku.text,
      _barcode.text,
    ].any((value) => value.trim().isNotEmpty);
    if (!_isEditing && !hasIdentifier) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a specification, SKU, or barcode to identify it.'),
        ),
      );
      return;
    }

    Navigator.of(context).pop(
      ProductVariantEditorResult(
        input: ProductVariantInput(
          ram: _ram.text,
          storage: _storage.text,
          color: _color.text,
          sku: _sku.text,
          barcode: _barcode.text,
          purchasePrice: double.parse(_purchasePrice.text.trim()),
          sellingPrice: double.parse(_sellingPrice.text.trim()),
          minStock: int.parse(_minimumStock.text.trim()),
        ),
        openingQuantity:
            _isEditing ? 0 : double.parse(_openingQuantity.text.trim()),
      ),
    );
  }
}
