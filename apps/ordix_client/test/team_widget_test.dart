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
import 'package:ordix_client/features/team/domain/team.dart';
import 'package:ordix_client/features/team/presentation/team_providers.dart';
import 'widget_test.dart' show FakePreferences, FakeHealthRepository;

class FakeTeam implements TeamRepository {
  bool active = true;
  int reads = 0;
  @override
  Future<List<TeamMember>> members(String token, String org, int offset) async {
    reads++;
    return [TeamMember(id: 'target', name: 'Test member', email: 'test@example.test', role: 'member', active: active)];
  }
  @override
  Future<List<TeamEvent>> audit(String token, String org, int offset) async => [];
  @override
  Future<void> add(String token, String org, String email) async {}
  @override
  Future<void> setActive(String token, String org, String id, bool value) async { active = value; }
}

void main() {
  for (final width in [390.0, 1366.0]) {
    testWidgets('owner can disable a member at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final team = FakeTeam();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          preferencesRepositoryProvider.overrideWithValue(FakePreferences()),
          healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
          initialSessionProvider.overrideWithValue(const Session(token: 'test', displayName: 'Test', email: 'owner@example.test')),
          selectedWorkspaceProvider.overrideWith((ref) => const Workspace(id: 'org', name: 'Synthetic', role: 'owner')),
          teamRepositoryProvider.overrideWithValue(team),
        ],
        child: const OrdixApp(),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Team'));
      await tester.pumpAndSettle();
      expect(find.text('Test member'), findsOneWidget);
      final toggle = find.widgetWithText(OutlinedButton, 'Disable access');
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await tester.pumpAndSettle();
      expect(team.active, isFalse);
      expect(find.text('Membership disabled'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('member cannot open team data', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final team = FakeTeam();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        preferencesRepositoryProvider.overrideWithValue(FakePreferences()),
        healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
        initialSessionProvider.overrideWithValue(const Session(token: 'test', displayName: 'Test', email: 'member@example.test')),
        selectedWorkspaceProvider.overrideWith((ref) => const Workspace(id: 'org', name: 'Synthetic', role: 'member')),
        teamRepositoryProvider.overrideWithValue(team),
      ],
      child: const OrdixApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Team'));
    await tester.pumpAndSettle();
    expect(find.text('Only the company owner can manage access.'), findsOneWidget);
    expect(team.reads, 0);
  });
}
