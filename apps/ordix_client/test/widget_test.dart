import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordix_client/app/ordix_app.dart';
import 'package:ordix_client/features/system/domain/health_repository.dart';
import 'package:ordix_client/features/system/presentation/health_providers.dart';

class FakeHealthRepository implements HealthRepository {
  @override
  Future<bool> isHealthy() async => true;
}

void main() {
  testWidgets('shows connected API state', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        healthRepositoryProvider.overrideWithValue(FakeHealthRepository()),
      ],
      child: const OrdixApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('API connected'), findsOneWidget);
  });
}
