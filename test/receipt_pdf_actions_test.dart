import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/data/models/models.dart';
import 'package:wm_app/features/receipts/providers/receipt_pdf_actions_provider.dart';

import 'support/receipt_test_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ReceiptTestFixture fixture;

  setUpAll(() async {
    fixture = await createReceiptTestFixture();
  });

  tearDownAll(() => fixture.database.close());

  test('does not treat an unreported destination as a share failure', () async {
    expect(
      _shareWithPlatformResult(
          fixture.data, 'dev.fluttercommunity.plus/share/unavailable'),
      completion(ReceiptPdfActionResult.completed),
    );
  });

  test('maps a dismissed platform share to cancellation', () async {
    expect(
      await _shareWithPlatformResult(fixture.data, ''),
      ReceiptPdfActionResult.cancelled,
    );
  });

  test('maps a platform share selection without claiming delivery', () async {
    expect(
      await _shareWithPlatformResult(fixture.data, 'selected'),
      ReceiptPdfActionResult.completed,
    );
  });
}

Future<ReceiptPdfActionResult> _shareWithPlatformResult(
  ReceiptData data,
  String platformResult,
) async {
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  String? temporaryPdfPath;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(pathProviderChannel, (call) async {
    expect(call.method, 'getTemporaryDirectory');
    return Directory.systemTemp.path;
  });
  messenger.setMockMethodCallHandler(channel, (call) async {
    expect(call.method, 'shareFiles');
    final arguments = call.arguments as Map<Object?, Object?>;
    expect(arguments['mimeTypes'], ['application/pdf']);
    expect(arguments['subject'], 'Receipt ${data.receipt.receiptNumber}');
    temporaryPdfPath = (arguments['paths'] as List<Object?>).single as String;
    return platformResult;
  });

  try {
    return await const PlatformReceiptPdfActions().shareReceipt(data);
  } finally {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(pathProviderChannel, null);
    final path = temporaryPdfPath;
    if (path != null) {
      final file = File(path);
      if (await file.exists() &&
          file.parent.parent.path == Directory.systemTemp.path) {
        await file.parent.delete(recursive: true);
      }
    }
  }
}
