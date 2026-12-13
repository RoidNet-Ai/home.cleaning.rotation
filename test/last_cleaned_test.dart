import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';

/// "Last done" is a sentence with a number in it, so it gets the same treatment
/// as every other count: the numeral formatted by the app, the plural form from
/// the table, and no numeral at all on the singular.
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

  testWidgets('today, yesterday, two days and the rest', (t) async {
    final c = await context(t);
    final l = AppLocalizations.of(c)!;
    // The card's subject is the room, so a bare اليوم read as the room being
    // done. The line names the last task, which is what the value is.
    expect(l.lastCleaned(c.num(0), 0), 'آخر مهمة اليوم');
    expect(l.lastCleaned(c.num(1), 1), 'أمس');
    expect(l.lastCleaned(c.num(2), 2), 'قبل يومين');
    expect(l.lastCleaned(c.num(3), 3), 'قبل ٣ أيام');
    expect(l.lastCleaned(c.num(11), 11), 'قبل ١١ يومًا');
    // The singular cases carry no numeral at all.
    expect(RegExp(r'[٠-٩]').hasMatch(l.lastCleaned(c.num(1), 1)), isFalse);
  });

  testWidgets('no Latin digit reaches the sentence', (t) async {
    final c = await context(t);
    final l = AppLocalizations.of(c)!;
    for (final n in [0, 1, 2, 3, 10, 11, 40]) {
      final line = l.lastCleaned(c.num(n), n);
      expect(
        RegExp(r'[0-9]').hasMatch(line),
        isFalse,
        reason: 'Latin digit in "$line"',
      );
    }
  });
}
