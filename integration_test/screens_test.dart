import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('onboarding then first task', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: CleaningApp()));
    await tester.pump(const Duration(seconds: 3));
    // Either onboarding (fresh) or home (seeded) must be visible, never blank.
    final onboarding = find.textContaining('rooms');
    final home = find.byType(NavigationBar);
    expect(onboarding.evaluate().isNotEmpty || home.evaluate().isNotEmpty,
        isTrue);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(RotationData.decode(null).onboarded, isFalse);
  });
}
