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
  for (final (width, empty) in [(360.0, false), (1366.0, false), (1366.0, true)]) {
    testWidgets('command center separates action, workflow and finance at $width (empty: $empty)', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final requests = <Uri>[];
      final client = MockClient((request) async {
        requests.add(request.url);
        return http.Response.bytes(utf8.encode(jsonEncode({
          'as_of': '2026-12-11T00:00:00+02:00',
          'contract_count': empty ? 0 : 1, 'work_order_count': empty ? 0 : 1, 'claim_count': empty ? 0 : 1,
          'alert_count': 0, 'affected_records': 0, 'filtered_count': 0,
          'severity_counts': {}, 'alerts': [],
          'pipeline': {'phases': [{'name': 'تحت التنفيذ', 'count': empty ? 0 : 1}], 'overdue': 0, 'follow_up_due': 0, 'untracked': 0, 'finished': 0},
          'portfolio': {'po_metrics': {'excluded_contracts': 0, 'groups': []}},
          'claim_metrics': {'excluded_orders': 0, 'groups': []},
        })), 200, headers: {'content-type': 'application/json; charset=utf-8'});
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
      expect(requests, hasLength(1), reason: 'The initial commercial read must complete');
      expect(requests.single.path, '/api/v1/organizations/org/command-center');
      expect(requests.single.queryParameters['limit'], '10');
      expect(find.text('Could not load command center. No current totals are available.'), findsNothing,
          reason: 'The UTF-8 JSON fixture must load successfully');
      expect(find.text('High priority alerts'), findsOneWidget);
      expect(find.text('Commercial register'), findsOneWidget);
      expect(find.text('Operations desk'), findsOneWidget);
      expect(find.textContaining('Updated ·'), findsOneWidget);
      expect(find.text('Your workspace is ready'), empty ? findsOneWidget : findsNothing);
      expect(find.text('Start with contracts'), empty ? findsOneWidget : findsNothing);
      // ContractPortfolio is one eagerly built Column inside the page ListView.
      // Reveal its actual descendant instead of choosing among the shell's
      // multiple Scrollables (desktop also has a scrolling sidebar).
      Future<void> reveal(Finder target) async {
        expect(target, findsOneWidget);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget);
      }

      final actions = find.byKey(const ValueKey('dashboard-actions'));
      final workflow = find.byKey(const ValueKey('dashboard-workflow'));
      final finance = find.byKey(const ValueKey('dashboard-financial'));
      expect(actions, findsOneWidget, reason: 'Successful overview data must render the tabs');
      expect(tester.widget<ChoiceChip>(actions).selected, isTrue);
      expect(find.text('No matching alerts in the available checks.'), findsOneWidget);
      await reveal(workflow);
      await tester.tap(workflow);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(workflow).selected, isTrue);
      expect(find.text('No matching alerts in the available checks.'), findsNothing);
      final claimCount = find.text(empty ? '0 noncancelled claims' : '1 noncancelled claims');
      await reveal(claimCount);
      expect(find.text('تحت التنفيذ'), findsOneWidget, reason: 'Arabic response text must survive decoding');
      await reveal(finance);
      await tester.tap(finance);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(finance).selected, isTrue);
      expect(claimCount, findsNothing);
      await reveal(find.text('No comparable contract allocation values.'));
      await reveal(actions);
      await tester.tap(actions);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(actions).selected, isTrue);
      await reveal(find.text('No matching alerts in the available checks.'));
      expect(requests, hasLength(1), reason: 'Switching dashboard sections must not reload the API');
      expect(tester.takeException(), isNull);
    });
  }
}
