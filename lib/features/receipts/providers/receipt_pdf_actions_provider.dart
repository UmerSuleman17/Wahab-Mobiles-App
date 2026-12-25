import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/receipts/services/receipt_pdf_builder.dart';

enum ReceiptPdfActionResult { completed, cancelled }

abstract interface class ReceiptPdfActions {
  Future<ReceiptPdfActionResult> printReceipt(ReceiptData data);

  Future<ReceiptPdfActionResult> shareReceipt(ReceiptData data,
      {Rect? sharePositionOrigin});
}

class ReceiptPdfShareUnavailableException implements Exception {
  const ReceiptPdfShareUnavailableException();
}

class PlatformReceiptPdfActions implements ReceiptPdfActions {
  const PlatformReceiptPdfActions({
    this.pdfBuilder = const ReceiptPdfBuilder(),
  });

  final ReceiptPdfBuilder pdfBuilder;

  @override
  Future<ReceiptPdfActionResult> printReceipt(ReceiptData data) async {
    final bytes = await pdfBuilder.build(data);
    final printed = await Printing.layoutPdf(
      name: pdfBuilder.fileNameFor(data),
      format: PdfPageFormat.a4,
      onLayout: (_) async => bytes,
    );
    return printed
        ? ReceiptPdfActionResult.completed
        : ReceiptPdfActionResult.cancelled;
  }

  @override
  Future<ReceiptPdfActionResult> shareReceipt(ReceiptData data,
      {Rect? sharePositionOrigin}) async {
    final bytes = await pdfBuilder.build(data);
    try {
      final result = await Share.shareXFiles(
        [
          XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: pdfBuilder.fileNameFor(data),
          ),
        ],
        subject: pdfBuilder.documentTitleFor(data),
        sharePositionOrigin: sharePositionOrigin,
      );
      return result.status == ShareResultStatus.dismissed
          ? ReceiptPdfActionResult.cancelled
          : ReceiptPdfActionResult.completed;
    } on Exception {
      if (kIsWeb) throw const ReceiptPdfShareUnavailableException();
      rethrow;
    }
  }
}

final receiptPdfActionsProvider = Provider<ReceiptPdfActions>(
  (ref) => const PlatformReceiptPdfActions(),
);
