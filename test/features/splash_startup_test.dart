import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/repository_providers.dart';
import 'package:wm_app/data/repositories/auth_repository.dart';
import 'package:wm_app/data/repositories/business_repository.dart';
import 'package:wm_app/features/splash/presentation/splash_screen.dart';

void main() {
  test('keeps the production splash minimum at two seconds', () {
    expect(
      const SplashScreen().minimumDisplayDuration,
      const Duration(seconds: 2),
    );
  });

  testWidgets('routes an unconfigured business to setup without reading admin',
      (tester) async {
    final business = _FakeBusinessRepository(setupComplete: false);
    final auth = _FakeAuthRepository(admin: null);
    final router = _createRouter();

    await _withRouterCleanup(tester, router, () async {
      await _pumpSplash(tester, router, business, auth);
      await tester.pumpAndSettle();

      expect(find.text('Setup destination'), findsOneWidget);
      expect(business.calls, 1);
      expect(auth.calls, 0);
    });
  });

  testWidgets('routes a configured business with an admin to login',
      (tester) async {
    final business = _FakeBusinessRepository(setupComplete: true);
    final auth = _FakeAuthRepository(
      admin: AdminEntry(
        id: 'admin-1',
        pinHash: 'stored-hash',
        createdAt: DateTime(2026, 10, 27),
      ),
    );
    final router = _createRouter();

    await _withRouterCleanup(tester, router, () async {
      await _pumpSplash(tester, router, business, auth);
      await tester.pumpAndSettle();

      expect(find.text('Login destination'), findsOneWidget);
      expect(business.calls, 1);
      expect(auth.calls, 1);
    });
  });

  testWidgets('routes a configured business without an admin to setup',
      (tester) async {
    final business = _FakeBusinessRepository(setupComplete: true);
    final auth = _FakeAuthRepository(admin: null);
    final router = _createRouter();

    await _withRouterCleanup(tester, router, () async {
      await _pumpSplash(tester, router, business, auth);
      await tester.pumpAndSettle();

      expect(find.text('Setup destination'), findsOneWidget);
      expect(business.calls, 1);
      expect(auth.calls, 1);
    });
  });

  testWidgets('cancels startup work when removed before the delay expires',
      (tester) async {
    final business = _FakeBusinessRepository(setupComplete: false);
    final auth = _FakeAuthRepository(admin: null);
    final router = _createRouter(delay: const Duration(days: 1));

    await _withRouterCleanup(tester, router, () async {
      await _pumpSplash(tester, router, business, auth);
      expect(find.text('Setup destination'), findsNothing);
    });
    await tester.pump(const Duration(days: 1));

    expect(business.calls, 0);
    expect(auth.calls, 0);
  });
}

GoRouter _createRouter({Duration delay = Duration.zero}) => GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => SplashScreen(minimumDisplayDuration: delay),
        ),
        GoRoute(
          path: '/setup',
          builder: (_, __) => const Scaffold(body: Text('Setup destination')),
        ),
        GoRoute(
          path: '/login',
          builder: (_, __) => const Scaffold(body: Text('Login destination')),
        ),
      ],
    );

Future<void> _pumpSplash(
  WidgetTester tester,
  GoRouter router,
  BusinessRepository business,
  AuthRepository auth,
) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        businessRepositoryProvider.overrideWithValue(business),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
}

Future<void> _withRouterCleanup(
  WidgetTester tester,
  GoRouter router,
  Future<void> Function() body,
) async {
  try {
    await body();
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    router.dispose();
  }
}

class _FakeBusinessRepository extends BusinessRepository {
  _FakeBusinessRepository({required this.setupComplete})
      : super(_UnusedDatabase());

  final bool setupComplete;
  int calls = 0;

  @override
  Future<bool> isSetupComplete() async {
    calls++;
    return setupComplete;
  }
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository({required this.admin}) : super(_UnusedDatabase());

  final AdminEntry? admin;
  int calls = 0;

  @override
  Future<AdminEntry?> getAdmin() async {
    calls++;
    return admin;
  }
}

class _UnusedDatabase implements AppDatabase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
