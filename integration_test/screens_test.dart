import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

/// Runs on a real Android emulator and captures what the app actually draws.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // convertFlutterSurfaceToImage keeps the previous frame on the surface until
  // the next one is painted, so a shot taken straight after pumpAndSettle shows
  // the screen we just left. Pump again before every grab.
  Future<void> capture(WidgetTester t, String name) async {
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    await binding.takeScreenshot(name);
  }

  testWidgets('walk the cleaning flow and capture the real screens', (t) async {
    await binding.convertFlutterSurfaceToImage();
    t.binding.platformDispatcher.localeTestValue = const Locale('ar');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);

    await t.pumpWidget(const ProviderScope(child: CleaningApp()));
    await t.pumpAndSettle();
    expect(find.text('كم عندك من وقت للتنظيف؟'), findsWidgets);
    await capture(t, 'cleaning-home-ar');

    await t.tap(find.text('١٠ دقيقة'));
    await t.pumpAndSettle();
    expect(find.text('لأي غرض تنظّف اليوم؟'), findsWidgets);
    await capture(t, 'cleaning-choose-ar');

    await t.tap(find.byTooltip('الإعدادات'));
    await t.pumpAndSettle();
    expect(find.text('الإعدادات'), findsWidgets);
    await capture(t, 'cleaning-settings-ar');

    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('لأي غرض تنظّف اليوم؟'), findsWidgets);

    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsWidgets);
    await capture(t, 'cleaning-plan-ar');

    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    await capture(t, 'cleaning-plan-checked-ar');
    await t.tap(find.byType(CheckboxListTile).at(1));
    await t.pumpAndSettle();

    await t.tap(find.text('إنهاء تنظيف اليوم'));
    await t.pumpAndSettle();
    expect(find.text('انتهيت لليوم'), findsWidgets);
    expect(find.byType(TodaySummary), findsOneWidget);
    await capture(t, 'cleaning-done-ar');
  });
}
