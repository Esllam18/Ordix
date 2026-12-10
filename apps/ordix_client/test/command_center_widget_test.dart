import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ordix_client/app/ordix_app.dart';
import 'package:ordix_client/features/contracts/data/contracts_api.dart';
import 'package:ordix_client/features/contracts/presentation/contracts_page.dart';
import 'package:ordix_client/features/identity/domain/session.dart';
import 'package:ordix_client/features/identity/presentation/session_controller.dart';
import 'package:ordix_client/features/organizations/domain/workspace.dart';
import 'package:ordix_client/features/organizations/presentation/workspace_providers.dart';
import 'package:ordix_client/features/settings/presentation/preferences_controller.dart';
import 'widget_test.dart' show FakePreferences;

void main() {
  for (final width in [360.0, 1366.0]) {
    testWidgets('command center separates action, workflow and finance at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final client = MockClient((request) async {
        expect(request.url.path, '/api/v1/organizations/org/command-center');
        expect(request.url.queryParameters['limit'], '10');
        return http.Response(jsonEncode({
          'as_of': '2026-12-11T00:00:00+02:00',
          'contract_count': 1, 'work_order_count': 1, 'claim_count': 1,
          'alert_count': 0, 'affected_records': 0, 'filtered_count': 0,
          'severity_counts': {}, 'alerts': [],
          'pipeline': {'phases': [{'name': 'تحت التنفيذ', 'count': 1}], 'overdue': 0, 'follow_up_due': 0, 'untracked': 0, 'finished': 0},
          'portfolio': {'po_metrics': {'excluded_contracts': 0, 'groups': []}},
          'claim_metrics': {'excluded_orders': 0, 'groups': []},
        }), 200);
      });
      addTearDown(client.close);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          preferencesRepositoryProvider.overrideWithValue(FakePreferences()),
          initialSessionProvider.overrideWithValue(const Session(token: 'test', displayName: 'Test', email: 'test@example.test')),
          selectedWorkspaceProvider.overrideWith((ref) => const Workspace(id: 'org', name: 'Synthetic', role: 'owner')),
          contractsApiProvider.overrideWithValue(ContractsApi(client, Uri.parse('https://example.test'))),
        ],
        child: const OrdixApp(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Command center'), findsOneWidget);
      final workflow = find.byKey(const ValueKey('dashboard-workflow'));
      await tester.scrollUntilVisible(workflow, 150);
      await tester.tap(workflow);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('1 noncancelled claims'), 100);
      expect(find.text('1 noncancelled claims'), findsOneWidget);
      final finance = find.byKey(const ValueKey('dashboard-financial'));
      await tester.scrollUntilVisible(finance, -100);
      await tester.tap(finance);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('No comparable contract allocation values.'), 100);
      expect(find.text('No comparable contract allocation values.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
