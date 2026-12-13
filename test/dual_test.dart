import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';

/// Arabic carries the dual in the noun itself, so two tasks are مهمتان and two
/// minutes are دقيقتان, with no numeral in front of them. A count that prints
/// "٢ مهمتان" says two twice and reads as a mistake.
void main() {
  late AppLocalizations ar;
  late BuildContext context;

  setUp(() async {
    ar = await AppLocalizations.delegate.load(const Locale('ar'));
  });

  testWidgets('the dual carries no numeral', (t) async {
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(tasksLabel(context, 2), 'مهمتان');
    expect(minutesLabel(context, 2), 'دقيقتان');
    // Every other count keeps its numeral, in Arabic-Indic digits.
    expect(tasksLabel(context, 3), '٣ مهام');
    expect(tasksLabel(context, 11), '١١ مهمة');
    expect(minutesLabel(context, 3), '٣ دقائق');
    expect(minutesLabel(context, 11), '١١ دقيقة');
    // And the sentence the home screen builds reads correctly at two.
    expect(
      '${tasksLabel(context, 2)} ${ar.inLastWeek('٧')}',
      startsWith('مهمتان'),
    );
  });
}
