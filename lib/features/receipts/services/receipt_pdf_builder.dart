import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:wm_app/core/constants/enums.dart';
import 'package:wm_app/features/products/presentation/product_variant_label.dart';
import 'package:wm_app/data/models/models.dart';

import 'receipt_logo_loader.dart';

typedef ReceiptLogoLoader = Future<Uint8List?> Function(String path);

class ReceiptPdfBuilder {
  const ReceiptPdfBuilder({this.logoLoader});

  final ReceiptLogoLoader? logoLoader;

  Future<Uint8List> build(ReceiptData data) async {
    final logo = await _loadLogo(data);
    try {
      return await _buildDocument(data, logo).save();
    } catch (_) {
      if (logo == null) rethrow;
      return _buildDocument(data, null).save();
    }
  }

  String documentTitleFor(ReceiptData data) =>
      'Receipt ${data.receipt.receiptNumber}';

  String fileNameFor(ReceiptData data) {
    final safeNumber = data.receipt.receiptNumber
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^[_-]+|[_-]+$'), '');
    return 'receipt_${safeNumber.isEmpty ? 'receipt' : safeNumber}.pdf';
  }

  Future<pw.ImageProvider?> _loadLogo(ReceiptData data) async {
    final settings = data.settings;
    final path = data.business?.logoPath?.trim();
    if (settings?.showLogo != true || path == null || path.isEmpty) {
      return null;
    }

    try {
      final bytes = await (logoLoader ?? loadReceiptLogoBytes)(path);
      if (bytes == null || bytes.isEmpty) return null;
      return pw.MemoryImage(bytes);
    } catch (_) {
      return null;
    }
  }

  pw.Document _buildDocument(ReceiptData data, pw.ImageProvider? logo) {
    final document = pw.Document(
      title: documentTitleFor(data),
      creator: 'WM_APP',
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: pdf.PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 58, 36, 42),
        maxPages: 200,
        theme: pw.ThemeData.withFont(
          base: pw.Font.helvetica(),
          bold: pw.Font.helveticaBold(),
        ),
        header: (_) => _pageHeader(data),
        footer: (context) => _pageFooter(context),
        build: (_) => _buildContents(data, logo),
      ),
    );
    return document;
  }

  List<pw.Widget> _buildContents(ReceiptData data, pw.ImageProvider? logo) {
    final settings = data.settings;
    final business = data.business;
    final showBusinessInfo = settings?.showBusinessInfo ?? true;
    final widgets = <pw.Widget>[];

    if (logo != null) {
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Center(
            child: pw.Image(
              logo,
              width: 120,
              height: 58,
              fit: pw.BoxFit.contain,
            ),
          ),
        ),
      );
    }

    if (showBusinessInfo && business != null) {
      final lines = <pw.Widget>[
        pw.Text(
          business.name,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            fontSize: 17,
            fontWeight: pw.FontWeight.bold,
            color: _navy,
          ),
        ),
        if (_hasText(business.address))
          pw.Text(business.address!, textAlign: pw.TextAlign.center),
        if (_hasText(business.phone))
          pw.Text('Phone: ${business.phone}', textAlign: pw.TextAlign.center),
        if (_hasText(business.email))
          pw.Text('Email: ${business.email}', textAlign: pw.TextAlign.center),
      ];
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Column(children: lines),
        ),
      );
    }

    if (_hasText(settings?.header)) {
      widgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Center(
            child: pw.Text(
              settings!.header!,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(color: _muted),
            ),
          ),
        ),
      );
    }

    widgets.add(_receiptIdentity(data));
    if (data.isVoided) {
      widgets.add(
        pw.Container(
          width: double.infinity,
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.symmetric(vertical: 7),
          color: _ink,
          child: pw.Text(
            'VOIDED',
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              color: pdf.PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 15,
              letterSpacing: 2,
            ),
          ),
        ),
      );
    }

    if (_hasText(data.partyName) ||
        _hasText(data.partyPhone) ||
        data.dueDate != null) {
      widgets.add(pw.SizedBox(height: 10));
      widgets.add(_partyBlock(data));
    }

    widgets.add(pw.SizedBox(height: 14));
    if (_isPayment(data.type)) {
      widgets.add(_paymentVoucher(data));
    } else {
      widgets.add(_itemTable(data));
      widgets.add(pw.SizedBox(height: 12));
      widgets.add(_salePurchaseSummary(data));
    }

    if (_hasText(data.notes)) {
      widgets.add(pw.SizedBox(height: 12));
      widgets.add(_sectionLabel('Notes'));
      widgets.add(pw.SizedBox(height: 3));
      widgets.add(pw.Text(data.notes!));
    }

    if (_hasText(settings?.footer)) {
      widgets.add(pw.SizedBox(height: 18));
      widgets.add(
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.only(top: 9),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border, width: 0.7)),
          ),
          child: pw.Text(
            settings!.footer!,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(color: _muted, fontSize: 9),
          ),
        ),
      );
    }

    return widgets;
  }

  pw.Widget _receiptIdentity(ReceiptData data) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _border, width: 0.7),
        color: _pale,
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            _typeLabel(data.type),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
              letterSpacing: 0.7,
            ),
          ),
          pw.SizedBox(height: 6),
          _identityRow('Receipt number', data.receipt.receiptNumber),
          _identityRow(
            'Date',
            DateFormat('dd MMM yyyy, hh:mm a').format(data.receipt.createdAt),
          ),
        ],
      ),
    );
  }

  pw.Widget _partyBlock(ReceiptData data) {
    final lines = <pw.Widget>[];
    if (_hasText(data.partyName)) {
      lines.add(_identityRow(data.partyLabel ?? 'Party', data.partyName!));
    }
    if (_hasText(data.partyPhone)) {
      lines.add(_identityRow('Phone', data.partyPhone!));
    }
    if (data.dueDate != null) {
      lines.add(
        _identityRow(
            'Due date', DateFormat('dd MMM yyyy').format(data.dueDate!)),
      );
    }
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _border, width: 0.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: lines,
      ),
    );
  }

  pw.Widget _itemTable(ReceiptData data) {
    return pw.Table(
      tableWidth: pw.TableWidth.max,
      columnWidths: const {
        0: pw.FlexColumnWidth(3),
        1: pw.FixedColumnWidth(45),
        2: pw.FixedColumnWidth(77),
        3: pw.FixedColumnWidth(78),
      },
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _border, width: 0.5),
        bottom: pw.BorderSide(color: _border, width: 0.7),
      ),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: _pale),
          children: [
            _tableCell('ITEM / VARIANT', header: true),
            _tableCell('QTY',
                header: true, alignment: pw.Alignment.centerRight),
            _tableCell('UNIT PRICE',
                header: true, alignment: pw.Alignment.centerRight),
            _tableCell('LINE TOTAL',
                header: true, alignment: pw.Alignment.centerRight),
          ],
        ),
        for (final item in data.items)
          pw.TableRow(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 6,
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      item.productName,
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (item.variant != null)
                      pw.Text(
                        productVariantLabel(item.variant!),
                        style: const pw.TextStyle(
                          fontSize: 7.5,
                          color: _muted,
                        ),
                      ),
                  ],
                ),
              ),
              _tableCell(_quantity(item.quantity),
                  alignment: pw.Alignment.centerRight),
              _tableCell(_money(data, item.unitPrice),
                  alignment: pw.Alignment.centerRight),
              _tableCell(_money(data, item.total),
                  alignment: pw.Alignment.centerRight),
            ],
          ),
      ],
    );
  }

  pw.Widget _salePurchaseSummary(ReceiptData data) {
    final rows = <pw.Widget>[
      _summaryRow('Subtotal', _money(data, data.subtotal)),
      if (data.discount > 0)
        _summaryRow('Discount', _money(data, data.discount)),
      pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.symmetric(vertical: 4),
        padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: const pw.BoxDecoration(
          color: _pale,
          border: pw.Border(
            top: pw.BorderSide(color: _navy, width: 1),
            bottom: pw.BorderSide(color: _border, width: 0.6),
          ),
        ),
        child: _summaryRow('Total', _money(data, data.total), emphasized: true),
      ),
      if (data.amountPaid != null)
        _summaryRow('Amount paid', _money(data, data.amountPaid!)),
      if (data.balanceDue != null)
        _summaryRow('Balance due', _money(data, data.balanceDue!)),
      _summaryRow(
        'Payment method',
        data.amountPaid == null || data.amountPaid! <= 0
            ? 'No payment yet'
            : data.paymentMethod.label,
      ),
    ];
    return pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Container(
        width: 310,
        child: pw.Column(children: rows),
      ),
    );
  }

  pw.Widget _paymentVoucher(ReceiptData data) {
    final isSupplierPayment = data.type == ReceiptType.supplierPayment;
    final direction = isSupplierPayment ? 'PAID TO' : 'RECEIVED FROM';
    final fallbackParty = isSupplierPayment ? 'Supplier' : 'Customer';
    final partyName =
        _hasText(data.partyName) ? data.partyName! : fallbackParty;
    final amount = data.amountPaid ?? data.receipt.total;

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _border, width: 0.7),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            direction,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              color: _muted,
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 0.6,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            partyName,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 10),
            decoration: const pw.BoxDecoration(
              color: _pale,
              border: pw.Border(
                top: pw.BorderSide(color: _navy, width: 1),
                bottom: pw.BorderSide(color: _border, width: 0.6),
              ),
            ),
            child: pw.Column(
              children: [
                pw.Text(
                  'AMOUNT',
                  style: pw.TextStyle(
                    color: _muted,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  _money(data, amount),
                  style: pw.TextStyle(
                    color: _navy,
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          _identityRow('Payment method', data.paymentMethod.label),
          if (_hasText(data.partyPhone))
            _identityRow('Phone', data.partyPhone!),
        ],
      ),
    );
  }

  pw.Widget _pageHeader(ReceiptData data) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _border, width: 0.7)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'WM_APP RECEIPT',
            style: pw.TextStyle(
              fontSize: 8,
              color: _muted,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              data.receipt.receiptNumber,
              textAlign: pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _pageFooter(pw.Context context) {
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      padding: const pw.EdgeInsets.only(top: 5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _border, width: 0.5)),
      ),
      child: pw.Text(
        'Page ${context.pageNumber} of ${context.pagesCount}',
        style: const pw.TextStyle(fontSize: 8, color: _muted),
      ),
    );
  }

  pw.Widget _tableCell(
    String text, {
    bool header = false,
    pw.Alignment alignment = pw.Alignment.centerLeft,
  }) {
    return pw.Container(
      alignment: alignment,
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: pw.Text(
        text,
        textAlign: alignment == pw.Alignment.centerRight
            ? pw.TextAlign.right
            : pw.TextAlign.left,
        style: pw.TextStyle(
          fontSize: header ? 7 : 8.5,
          color: header ? _navy : _ink,
          fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  pw.Widget _identityRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 105,
            child: pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 8.5, color: _muted),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              textAlign: pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 9, color: _ink),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _summaryRow(
    String label,
    String value, {
    bool emphasized = false,
  }) {
    final style = pw.TextStyle(
      fontSize: emphasized ? 12 : 9,
      fontWeight: emphasized ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: emphasized ? _navy : _ink,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(child: pw.Text(label, style: style)),
          pw.SizedBox(width: 12),
          pw.Text(value, textAlign: pw.TextAlign.right, style: style),
        ],
      ),
    );
  }

  pw.Widget _sectionLabel(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 9,
        fontWeight: pw.FontWeight.bold,
        color: _navy,
      ),
    );
  }

  String _money(ReceiptData data, double amount) {
    final currency = data.business?.currency ?? 'PKR';
    return '$currency ${NumberFormat('#,##0.00').format(amount)}';
  }

  String _quantity(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  bool _isPayment(ReceiptType type) =>
      type == ReceiptType.supplierPayment ||
      type == ReceiptType.customerPayment;

  bool _hasText(String? value) => value?.trim().isNotEmpty ?? false;

  String _typeLabel(ReceiptType type) => switch (type) {
        ReceiptType.sale => 'SALE RECEIPT',
        ReceiptType.purchase => 'PURCHASE RECEIPT',
        ReceiptType.supplierPayment => 'SUPPLIER PAYMENT VOUCHER',
        ReceiptType.customerPayment => 'CUSTOMER PAYMENT VOUCHER',
      };
}

const _navy = pdf.PdfColor(0.12, 0.24, 0.38);
const _ink = pdf.PdfColor(0.12, 0.14, 0.17);
const _muted = pdf.PdfColor(0.38, 0.42, 0.47);
const _pale = pdf.PdfColor(0.94, 0.96, 0.98);
const _border = pdf.PdfColor(0.78, 0.81, 0.85);
