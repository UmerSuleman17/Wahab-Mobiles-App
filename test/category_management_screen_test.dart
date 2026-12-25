import 'dart:ffi';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/features/products/providers/product_providers.dart';
import 'package:wm_app/features/settings/presentation/category_management_screen.dart';
import 'package:wm_app/features/settings/presentation/settings_screen.dart';
import 'package:wm_app/services/category_service.dart';

class _FakeCategoryService extends CategoryService {
  _FakeCategoryService(super.database, this.categories);

  final List<Category> categories;
  String? createdName;

  @override
  Future<String> create({required String name}) async {
    createdName = name;
    categories.add(Category(id: 'new-category', name: name));
    return 'new-category';
  }
}

void main() {
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late List<Category> categories;
  late _FakeCategoryService service;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1').get();
    categories = [];
    service = _FakeCategoryService(database, categories);
  });

  tearDown(() => database.close());

  testWidgets('settings exposes product category management', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SettingsScreen()),
      ),
    );

    expect(find.text('Categories'), findsOneWidget);
  });

  testWidgets('category manager saves through the service', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          categoryServiceProvider.overrideWith((ref) => service),
          productCategoriesProvider.overrideWith((ref) async => categories),
        ],
        child: const MaterialApp(home: CategoryManagementScreen()),
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.byKey(const ValueKey('add-category')));
    await _pumpUi(tester);
    await tester.enterText(
      find.byKey(const ValueKey('category-name')),
      'Phones',
    );
    await tester.tap(find.byKey(const ValueKey('save-category')));
    await _pumpUi(tester);
    await _pumpFrames(tester);

    expect(service.createdName, 'Phones');
    expect(categories.single.name, 'Phones');
    expect(find.text('Phones'), findsOneWidget);
  });
}

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
