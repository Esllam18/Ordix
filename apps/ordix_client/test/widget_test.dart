import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_client/app/ordix_app.dart';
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

void main() {
  Future<void> pumpApp(WidgetTester tester, {bool ready = true}) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        healthRepositoryProvider.overrideWithValue(FakeHealthRepository(ready: ready)),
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
}
