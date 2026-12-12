import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Runs on a real Android emulator and captures what the app actually draws.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('walk the cleaning flow and capture the real screens', (t) async {
    await binding.convertFlutterSurfaceToImage();
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);

    await t.pumpWidget(const ProviderScope(child: CleaningApp()));
    await t.pumpAndSettle();
    await binding.takeScreenshot('cleaning-home-ar');

    await t.tap(find.text('١٠ دقيقة'));
    await t.pumpAndSettle();
    await binding.takeScreenshot('cleaning-choose-ar');

    await t.tap(find.byTooltip('الإعدادات'));
    await t.pumpAndSettle();
    await binding.takeScreenshot('cleaning-settings-ar');

    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    await binding.takeScreenshot('cleaning-plan-ar');

    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await binding.takeScreenshot('cleaning-plan-checked-ar');

    await t.tap(find.text('إنهاء تنظيف اليوم'));
    await t.pumpAndSettle();
    await binding.takeScreenshot('cleaning-done-ar');
  });
}
