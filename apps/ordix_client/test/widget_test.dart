import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_client/app/ordix_app.dart';
import 'package:ordix_client/features/identity/domain/session.dart';
import 'package:ordix_client/features/identity/presentation/session_controller.dart';
import 'package:ordix_client/features/settings/domain/workspace_preferences.dart';
import 'package:ordix_client/features/settings/presentation/preferences_controller.dart';
import 'package:ordix_client/features/system/domain/health_repository.dart';
import 'package:ordix_client/features/system/presentation/health_providers.dart';

class FakeHealthRepository implements HealthRepository {
  FakeHealthRepository({this.ready = true});
  final bool ready;

  @override
  Future<bool> isHealthy() async => true;

  @override
  Future<bool> isDatabaseReady() async => ready;
}

class FakePreferences implements PreferencesRepository {
  WorkspacePreferences value = const WorkspacePreferences();
  bool fail = false;

  @override
  WorkspacePreferences load() => value;

  @override
  Future<void> save(WorkspacePreferences value) async {
    if (fail) throw StateError('test failure');
    this.value = value;
  }
}

void main() {
  Future<void> pumpApp(WidgetTester tester, {bool ready = true, FakePreferences? preferences}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        initialSessionProvider.overrideWithValue(const Session(token: 'fake', displayName: 'Test', email: 'test@example.test')),
        healthRepositoryProvider.overrideWithValue(FakeHealthRepository(ready: ready)),
        preferencesRepositoryProvider.overrideWithValue(preferences ?? FakePreferences()),
      ],
      child: const OrdixApp(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('shows API and database separately', (tester) async {
    await pumpApp(tester, ready: false);
    expect(find.text('API connected'), findsOneWidget);
    expect(find.text('Database not ready'), findsOneWidget);
  });

  testWidgets('compact workspace opens settings', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    expect(find.text('Database ready'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop workspace uses expanded navigation', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    expect(find.text('WORKSPACE / 01'), findsOneWidget);
    expect(find.text('API connected'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic changes direction and dark theme survives a fresh app', (tester) async {
    final preferences = FakePreferences();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester, preferences: preferences);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(find.text('المظهر'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('المظهر'))), TextDirection.rtl);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpApp(tester, preferences: preferences);
    final context = tester.element(find.text('واجهة البرمجة متصلة'));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(Theme.of(context).brightness, Brightness.dark);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed preference write shows error without applying change', (tester) async {
    final preferences = FakePreferences()..fail = true;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester, preferences: preferences);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save preferences. Try again.'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
  });

  testWidgets('quick navigation finds settings and opens the real page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('navigation-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'settings');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
