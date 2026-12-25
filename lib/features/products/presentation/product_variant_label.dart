import 'package:wm_app/core/database/app_database.dart';

/// Returns a compact, stable identity for a product variant in movement forms
/// and stock history.
String productVariantLabel(ProductVariant variant) {
  final sku = variant.sku?.trim();
  final barcode = variant.barcode?.trim();
  final parts = <String>[
    if (variant.ram?.trim().isNotEmpty ?? false) variant.ram!.trim(),
    if (variant.storage?.trim().isNotEmpty ?? false) variant.storage!.trim(),
    if (variant.color?.trim().isNotEmpty ?? false) variant.color!.trim(),
    if (sku?.isNotEmpty ?? false) 'SKU $sku',
    if ((sku == null || sku.isEmpty) && (barcode?.isNotEmpty ?? false))
      'Barcode $barcode',
  ];

  if (parts.isNotEmpty) return parts.join(' · ');
  return variant.isDefault ? 'Default variant' : 'Variant';
}
