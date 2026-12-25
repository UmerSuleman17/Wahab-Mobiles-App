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
  testWidgets('storage initialization failure shows retry instead of setup',
      (tester) async {
    final business = _FailingBusinessRepository();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const SplashScreen(
            minimumDisplayDuration: Duration.zero,
          ),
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

    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            businessRepositoryProvider.overrideWithValue(business),
            authRepositoryProvider.overrideWithValue(_UnusedAuthRepository()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(
          find.text('Local business storage is unavailable'), findsOneWidget);
      expect(find.text('Setup destination'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(
          find.text('Local business storage is unavailable'), findsOneWidget);
      expect(find.text('Setup destination'), findsNothing);
      expect(business.calls, 2);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      router.dispose();
    }
  });
}

class _FailingBusinessRepository extends BusinessRepository {
  _FailingBusinessRepository() : super(_UnusedDatabase());

  int calls = 0;

  @override
  Future<bool> isSetupComplete() {
    calls++;
    return Future<bool>.error(StateError('local storage unavailable'));
  }
}

class _UnusedAuthRepository extends AuthRepository {
  _UnusedAuthRepository() : super(_UnusedDatabase());
}

class _UnusedDatabase implements AppDatabase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
