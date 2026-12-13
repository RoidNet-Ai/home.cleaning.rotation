import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';

/// The singular is the case nobody looks at, and Arabic does not put a numeral
/// on it. Both helpers own that so no screen has to remember.
void main() {
  Future<BuildContext> context(WidgetTester t) async {
    late BuildContext captured;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            captured = c;
            return const SizedBox();
          },
        ),
      ),
    );
    return captured;
  }

  testWidgets('one task and one minute are written without a numeral', (
    t,
  ) async {
    final c = await context(t);
    expect(tasksLabel(c, 1), 'مهمة واحدة');
    expect(minutesLabel(c, 1), 'دقيقة واحدة');
  });

  testWidgets('two is the dual: the noun alone, no numeral in front of it', (
    t,
  ) async {
    final c = await context(t);
    // Arabic carries two in the noun itself, so a numeral here would say it
    // twice.
    expect(tasksLabel(c, 2), 'مهمتان');
    expect(minutesLabel(c, 2), 'دقيقتان');
  });

  testWidgets('every other count keeps its numeral and its plural form', (
    t,
  ) async {
    final c = await context(t);
    expect(tasksLabel(c, 3), '٣ مهام');
    expect(tasksLabel(c, 11), '١١ مهمة');
    expect(minutesLabel(c, 10), '١٠ دقائق');
    expect(minutesLabel(c, 40), '٤٠ دقيقة');
  });

  testWidgets('no label carries a Latin digit', (t) async {
    final c = await context(t);
    for (final n in [0, 1, 2, 3, 10, 11, 40, 101]) {
      for (final label in [tasksLabel(c, n), minutesLabel(c, n)]) {
        expect(
          RegExp(r'[0-9]').hasMatch(label),
          isFalse,
          reason: 'Latin digit in "$label"',
        );
      }
    }
  });
}
