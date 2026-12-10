import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

void main() {
  for (final theme in [SignalTheme.light(), SignalTheme.dark()]) {
    testWidgets('wordmark stays LTR in ${theme.brightness.name}', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: Directionality(
          textDirection: TextDirection.rtl,
          child: OrdixWordmark(),
        )),
      ));
      expect(find.byType(OrdixMark), findsOneWidget);
      expect(Directionality.of(tester.element(find.text('ordix.'))), TextDirection.ltr);
      expect(tester.takeException(), isNull);
    });
  }
}
