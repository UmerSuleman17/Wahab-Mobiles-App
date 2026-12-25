import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wm_app/core/database/app_database.dart';
import 'package:wm_app/core/providers/bank_account_providers.dart';
import 'package:wm_app/core/widgets/bank_account_selector.dart';

void main() {
  final now = DateTime(2026, 10, 27);
  final accounts = [
    BankAccount(
      id: 'primary',
      bankName: 'Example Bank',
      accountHolder: 'Shop Owner',
      maskedIdentifier: '•••• 7890',
      nickname: 'Primary account',
      requiresReentry: false,
      createdAt: now,
      updatedAt: now,
    ),
    BankAccount(
      id: 'restore',
      bankName: 'Restored Bank',
      accountHolder: 'Shop Owner',
      maskedIdentifier: '•••• 4321',
      requiresReentry: true,
      createdAt: now,
      updatedAt: now,
    ),
  ];

  testWidgets('searches masked saved accounts and returns the chosen ID',
      (tester) async {
    String? selectedId;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankAccountsProvider.overrideWith((ref) async => accounts),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: BankAccountSelector(
              value: null,
              onChanged: (id) => selectedId = id,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('bank-account-picker')));
    await tester.pumpAndSettle();
    expect(find.text('Choose bank account'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'primary');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bank-account-primary')), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-account-restore')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('bank-account-primary')));
    await tester.pumpAndSettle();
    expect(selectedId, 'primary');
  });

  testWidgets('restored account requiring re-entry is not selectable',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankAccountsProvider.overrideWith((ref) async => accounts),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: BankAccountSelector(
              value: null,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('bank-account-picker')));
    await tester.pumpAndSettle();
    final restoredAccount = tester.widget<ListTile>(
      find.byKey(const ValueKey('bank-account-restore')),
    );
    expect(restoredAccount.onTap, isNull);
    expect(find.text('Re-enter'), findsOneWidget);
  });
}
