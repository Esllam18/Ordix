import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordix_client/app/ordix_app.dart';
import 'package:ordix_client/features/identity/domain/session.dart';
import 'package:ordix_client/features/identity/presentation/session_controller.dart';
import 'package:ordix_client/features/organizations/domain/workspace.dart';
import 'package:ordix_client/features/organizations/presentation/workspace_providers.dart';
import 'package:ordix_client/features/settings/presentation/preferences_controller.dart';
import 'package:ordix_client/features/system/presentation/health_providers.dart';
import 'widget_test.dart' show FakePreferences, FakeHealthRepository;

class FakeWorkspaces implements WorkspaceRepository {
  FakeWorkspaces({this.empty = false});
  final bool empty;
  int selections = 0;
  static const item = Workspace(id: 'test-id', name: 'Synthetic company', role: 'owner');

  @override
  Future<WorkspaceSnapshot> load(String token) async => WorkspaceSnapshot(
    profile: const AccountProfile(id: 'user', name: 'Test profile', email: 'test@example.test'),
    workspaces: empty ? [] : [item],
  );

  @override
  Future<Workspace> select(String token, String id) async {
    selections++;
    return item;
  }
}

void main() {
  for (final width in [390.0, 1366.0]) {
    testWidgets('profile and verified workspace selection at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = FakeWorkspaces();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          preferencesRepositoryProvider.overrideWithValue(FakePreferences()),
          healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
          initialSessionProvider.overrideWithValue(const Session(token: 'test', displayName: 'Test', email: 'test@example.test')),
          workspaceRepositoryProvider.overrideWithValue(repo),
        ],
        child: const OrdixApp(),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-workspaces')));
      await tester.pumpAndSettle();
      expect(find.text('Test profile'), findsOneWidget);
      final select = find.byKey(const ValueKey('select-test-id'));
      await tester.ensureVisible(select);
      await tester.tap(select);
      await tester.pumpAndSettle();
      expect(repo.selections, 1);
      expect(find.text('Current workspace'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('account without membership shows an honest empty state', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        preferencesRepositoryProvider.overrideWithValue(FakePreferences()),
        healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
        initialSessionProvider.overrideWithValue(const Session(token: 'empty', displayName: 'Test', email: 'test@example.test')),
        workspaceRepositoryProvider.overrideWithValue(FakeWorkspaces(empty: true)),
      ],
      child: const OrdixApp(),
    ));
    await tester.pumpAndSettle();
    // Check the initial compact shell as well as the empty workspace page.
    expect(tester.takeException(), isNull, reason: 'Initial 360px workspace shell');
    await tester.tap(find.byKey(const Key('open-workspaces')));
    await tester.pumpAndSettle();
    expect(find.text('No workspaces yet'), findsOneWidget);
    expect(find.text('Select workspace'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
