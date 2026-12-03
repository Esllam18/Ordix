import 'package:flutter_test/flutter_test.dart';
import 'package:ordix_design_system/ordix_design_system.dart';

void main() {
  test('SIGNAL primary colors remain stable', () {
    expect(SignalTheme.light().colorScheme.primary, SignalTheme.lightPrimary);
    expect(SignalTheme.dark().colorScheme.primary, SignalTheme.darkPrimary);
  });
}
