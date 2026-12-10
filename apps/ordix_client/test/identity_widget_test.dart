import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordix_client/app/ordix_app.dart';
import 'package:ordix_client/features/identity/domain/session.dart';
import 'package:ordix_client/features/identity/presentation/session_controller.dart';
import 'package:ordix_client/features/settings/presentation/preferences_controller.dart';
import 'package:ordix_client/features/system/presentation/health_providers.dart';

import 'widget_test.dart' show FakeHealthRepository, FakePreferences;

class FakeIdentity implements IdentityRepository {
  bool revoked = false;

  @override
  Future<Session> login(String email, String password) async {
    if (password != 'synthetic-password') throw const InvalidCredentials();
    return Session(token: 'fake-token', displayName: 'Test', email: email);
  }

  @override
  Future<void> logout(Session session) async {
    revoked = true;
  }
}

void main() {
  testWidgets('rejects wrong login, signs in, then revokes on logout', (tester) async {
    final identity = FakeIdentity();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        identityRepositoryProvider.overrideWithValue(identity),
        preferencesRepositoryProvider.overrideWithValue(FakePreferences()),
        healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
      ],
      child: const OrdixApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('API connected'), findsNothing);
    expect(find.text('ordix.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('login-email')), 'test@example.test');
    await tester.enterText(find.byKey(const Key('login-password')), 'wrong');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('login-password')));
    await tester.enterText(find.byKey(const Key('login-password')), 'synthetic-password');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('API connected'), findsOneWidget);
    await tester.tap(find.byTooltip('Sign out'));
    await tester.pumpAndSettle();
    expect(identity.revoked, isTrue);
    expect(find.byKey(const Key('login-email')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
