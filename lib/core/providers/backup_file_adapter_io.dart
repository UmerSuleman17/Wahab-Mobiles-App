import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:wm_app/core/backup/backup_file.dart';

BackupFileAdapter createBackupFileAdapter() => _IoBackupFileAdapter();

class _IoBackupFileAdapter implements BackupFileAdapter {
  @override
  Future<PickedBackupFile?> pickBackup() async {
    // iOS may not resolve the custom .wmbak extension to a registered UTI.
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final result = await FilePicker.platform.pickFiles(
      type: isIOS ? FileType.any : FileType.custom,
      allowedExtensions: isIOS ? null : const ['wmbak', 'db'],
      allowMultiple: false,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    if (isIOS &&
        !file.name.toLowerCase().endsWith('.wmbak') &&
        !file.name.toLowerCase().endsWith('.db')) {
      throw const FormatException('Unsupported backup file extension.');
    }
    return PickedBackupFile(
      name: file.name,
      bytes: file.bytes,
      nativePath: file.path,
    );
  }

  @override
  Future<bool> saveBackup(Uint8List bytes, String suggestedName) async {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save WM_APP backup',
      fileName: suggestedName,
      type: FileType.custom,
      allowedExtensions: const ['wmbak'],
      bytes: bytes,
    );
    if (path == null) return false;
    // iOS exports the supplied bytes through the document picker. The
    // destination URL may be outside the app sandbox.
    if (defaultTargetPlatform == TargetPlatform.iOS) return true;
    // Some desktop implementations return a target path and leave writing to
    // the caller; platforms that write the supplied bytes already are safe to
    // overwrite with the same content.
    final file = File(path);
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return true;
  }
}
