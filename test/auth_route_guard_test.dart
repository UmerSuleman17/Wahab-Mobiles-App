import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/providers/auth_session_provider.dart';
import 'package:wm_app/core/routing/app_router.dart';
import 'package:wm_app/core/routing/auth_route_guard.dart';
import 'package:wm_app/features/auth/presentation/login_screen.dart';
import 'package:wm_app/features/dashboard/presentation/dashboard_screen.dart';

void main() {
  test('unauthenticated users cannot open protected routes directly', () {
    for (final path in [
      '/dashboard',
      '/inventory',
      '/products/phone-1',
      '/settings/backup',
    ]) {
      expect(
        authRouteRedirect(location: path, isAuthenticated: false),
        '/login',
        reason: '$path should require an authenticated session',
      );
    }
  });

  test('splash, login, and setup remain available before authentication', () {
    for (final path in ['/', '/login', '/setup']) {
      expect(
        authRouteRedirect(location: path, isAuthenticated: false),
        isNull,
      );
    }
  });

  test('authenticated users stay on protected routes and leave auth pages', () {
    expect(
      authRouteRedirect(location: '/dashboard', isAuthenticated: true),
      isNull,
    );
    for (final path in ['/', '/login', '/setup']) {
      expect(
        authRouteRedirect(location: path, isAuthenticated: true),
        '/dashboard',
      );
    }
  });

  test('completed setup redirects back to login', () {
    expect(
      completedSetupRouteRedirect(
        location: '/setup',
        isSetupComplete: true,
      ),
      '/login',
    );
    expect(
      completedSetupRouteRedirect(
        location: '/setup',
        isSetupComplete: false,
      ),
      isNull,
    );
    expect(
      completedSetupRouteRedirect(
        location: '/login',
        isSetupComplete: true,
      ),
      isNull,
    );
  });

  testWidgets('production router blocks a direct protected deep link',
      (tester) async {
    final container = ProviderContainer();
    final router = container.read(appRouterProvider);
    addTearDown(router.dispose);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.go('/settings/backup');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('production router sends an authenticated user to dashboard',
      (tester) async {
    final container = ProviderContainer();
    container.read(authSessionProvider.notifier).state = true;
    final router = container.read(appRouterProvider);
    addTearDown(router.dispose);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(DashboardScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
