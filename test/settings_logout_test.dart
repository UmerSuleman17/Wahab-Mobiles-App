import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sqlite3/open.dart' as sqlite_open;
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/auth_session_provider.dart';
import 'package:wm_app/core/providers/service_providers.dart';
import 'package:wm_app/data/repositories/auth_repository.dart';
import 'package:wm_app/features/settings/presentation/settings_screen.dart';
import 'package:wm_app/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    sqlite_open.open.overrideFor(
      sqlite_open.OperatingSystem.windows,
      () => DynamicLibrary.open('winsqlite3.dll'),
    );
  }

  late AppDatabase database;
  late ProviderContainer container;
  late GoRouter router;
  late _RecordingAuthService authService;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    authService = _RecordingAuthService(AuthRepository(database));
    container = ProviderContainer(
      overrides: [authServiceProvider.overrideWith((ref) => authService)],
    );
    container.read(authSessionProvider.notifier).state = true;
    router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(
          path: '/settings',
          builder: (context, state) => const SettingsScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => const Scaffold(body: Text('Login page')),
        ),
      ],
    );
  });

  tearDown(() async {
    router.dispose();
    container.dispose();
    await database.close();
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('logout records an event and clears the session', (tester) async {
    await pumpSettings(tester);
    expect(find.byType(SettingsScreen), findsOneWidget);
    final logoutButton =
        find.byWidgetPredicate((widget) => widget is ElevatedButton);
    await tester.scrollUntilVisible(
      logoutButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(logoutButton, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.tap(logoutButton);
    await tester.pumpAndSettle();
    final isAuthenticated = container.read(authSessionProvider);
    final route = router.routeInformationProvider.value.uri.path;
    final isLoginVisible = find.text('Login page').evaluate().isNotEmpty;
    await tester.pumpWidget(const SizedBox.shrink());
    expect(isAuthenticated, isFalse);
    expect(authService.called, isTrue);
    expect(route, '/login');
    expect(isLoginVisible, isTrue);
    expect(container.read(authSessionProvider), isFalse);
  });

  testWidgets('logout still clears session when audit storage fails',
      (tester) async {
    await pumpSettings(tester);
    authService.shouldFail = true;

    final logoutButton =
        find.byWidgetPredicate((widget) => widget is ElevatedButton);
    await tester.scrollUntilVisible(
      logoutButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(logoutButton);
    await tester.pumpAndSettle();
    final isAuthenticated = container.read(authSessionProvider);
    final route = router.routeInformationProvider.value.uri.path;
    final isLoginVisible = find.text('Login page').evaluate().isNotEmpty;
    final warningVisible = find
        .text('Logged out, but the audit event could not be saved.')
        .evaluate()
        .isNotEmpty;
    await tester.pumpWidget(const SizedBox.shrink());

    expect(isLoginVisible, isTrue);
    expect(isAuthenticated, isFalse);
    expect(route, '/login');
    expect(warningVisible, isTrue);
    expect(authService.called, isTrue);
  });
}

class _RecordingAuthService extends AuthService {
  _RecordingAuthService(super.authRepository);

  var shouldFail = false;
  var called = false;

  @override
  Future<void> recordLogout() async {
    called = true;
    if (shouldFail) throw StateError('audit unavailable');
  }
}
