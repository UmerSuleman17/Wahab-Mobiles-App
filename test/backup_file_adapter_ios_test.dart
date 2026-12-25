import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/providers/backup_file_adapter_io.dart';

void main() {
  late FilePicker previousPicker;
  late _RecordingPicker picker;

  setUp(() {
    previousPicker = FilePicker.platform;
    picker = _RecordingPicker();
    FilePicker.platform = picker;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });

  tearDown(() {
    FilePicker.platform = previousPicker;
    debugDefaultTargetPlatformOverride = null;
  });

  test('iOS accepts portable backups without a registered UTI', () async {
    picker.result = FilePickerResult([
      PlatformFile(name: 'backup.wmbak', size: 2, bytes: Uint8List(2)),
    ]);
    final file = await createBackupFileAdapter().pickBackup();
    expect(picker.type, FileType.any);
    expect(picker.extensions, isNull);
    expect(file?.name, 'backup.wmbak');
    expect(file?.bytes, hasLength(2));
  });

  test('iOS rejects unrelated files before restore', () async {
    picker.result = FilePickerResult([
      PlatformFile(name: 'other.txt', size: 1, bytes: Uint8List(1)),
    ]);
    await expectLater(
      createBackupFileAdapter().pickBackup(),
      throwsFormatException,
    );
  });

  test('iOS treats document export as complete without writing its URL',
      () async {
    picker.savedPath = '/outside-sandbox/backup.wmbak';
    expect(
      await createBackupFileAdapter().saveBackup(Uint8List(2), 'backup.wmbak'),
      isTrue,
    );
    expect(picker.savedBytes, hasLength(2));
  });
}

class _RecordingPicker extends FilePicker {
  FilePickerResult? result;
  FileType? type;
  List<String>? extensions;
  String? savedPath;
  Uint8List? savedBytes;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    this.type = type;
    extensions = allowedExtensions;
    return result;
  }

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    savedBytes = bytes;
    return savedPath;
  }
}
