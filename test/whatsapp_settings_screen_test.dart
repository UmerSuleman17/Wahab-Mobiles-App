import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/database/ledger.dart';
import 'package:wm_app/core/providers/database_provider.dart';
import 'package:wm_app/data/repositories/settings_repository.dart';
import 'package:wm_app/features/settings/presentation/whatsapp_settings_screen.dart';
import 'package:wm_app/services/whatsapp_service.dart';

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  var databaseClosed = false;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    databaseClosed = false;
  });
  tearDown(() async {
    if (!databaseClosed) await database.close();
  });

  testWidgets('loads default template and saves a custom manual message',
      (tester) async {
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const WhatsappSettingsScreen(),
                  ),
                ),
                child: const Text('Open settings'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final field = find.byKey(const ValueKey('whatsapp-reminder-template'));
    expect(tester.widget<TextField>(field).controller!.text,
        WhatsAppService.defaultReminderTemplate);
    expect(find.textContaining('Automatic WhatsApp delivery is not available'),
        findsOneWidget);

    await tester.enterText(field, 'Hello [Customer Name], [Remaining Amount]');
    await tester.ensureVisible(
      find.byKey(const ValueKey('save-whatsapp-template')),
    );
    await tester.tap(find.byKey(const ValueKey('save-whatsapp-template')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Open settings'), findsOneWidget);
    final savedTemplate = await SettingsRepository(database)
        .getSetting(SettingKeys.reminderTemplate);
    expect(
      savedTemplate,
      'Hello [Customer Name], [Remaining Amount]',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await database.close();
    databaseClosed = true;
  });
}
