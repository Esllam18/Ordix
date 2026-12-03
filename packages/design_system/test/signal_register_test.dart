import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

void main() {
  for (final width in [360.0, 1000.0]) {
    testWidgets('register fits width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        theme: SignalTheme.light(),
        home: const Scaffold(body: SignalRegister(
          records: [
            SignalRecord(title: 'Sample record', reference: 'LAB-001',
              status: 'Approved', tone: SignalTone.success),
          ],
          titleLabel: 'Name', referenceLabel: 'Reference',
          statusLabel: 'Status', emptyLabel: 'No records',
        )),
      ));
      expect(find.text('Sample record'), findsOneWidget);
      expect(find.text('Name'), width < 640 ? findsNothing : findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('register renders empty state', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: SignalTheme.dark(),
      home: const Scaffold(body: SignalRegister(
        records: [], titleLabel: 'Name', referenceLabel: 'Reference',
        statusLabel: 'Status', emptyLabel: 'No records',
      )),
    ));
    expect(find.text('No records'), findsOneWidget);
  });
}
