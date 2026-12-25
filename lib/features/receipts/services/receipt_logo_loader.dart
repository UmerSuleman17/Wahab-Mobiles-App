import 'package:flutter/services.dart';

import 'receipt_logo_file_stub.dart'
    if (dart.library.io) 'receipt_logo_file_io.dart' as file_loader;

Future<Uint8List?> loadReceiptLogoBytes(String path) async {
  try {
    final asset = await rootBundle.load(path);
    return asset.buffer.asUint8List(
      asset.offsetInBytes,
      asset.lengthInBytes,
    );
  } catch (_) {
    return file_loader.loadReceiptLogoFile(path);
  }
}
