import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n_guard.dart';

/// Guards the rule that Arabic UI never shows Latin digits.
void main() {
  final arabic =
      jsonDecode(File('lib/l10n/app_ar.arb').readAsStringSync())
          as Map<String, dynamic>;
  final latin = RegExp(r'[0-9]');

  test('no Arabic UI string contains a Latin digit or a Latin decimal mark', () {
    final offenders = <String>[];
    final latinDot = RegExp('[٠-٩]\\.[٠-٩]');
    for (final entry in arabic.entries) {
      if (entry.key.startsWith('@')) continue;
      final value = entry.value;
      if (value is! String) continue;
      final text = userVisibleText(value);
      if (latin.hasMatch(text) || latinDot.hasMatch(text)) {
        offenders.add(entry.key);
      }
    }
    expect(offenders, isEmpty, reason: 'Latin numerals in: $offenders');
  });

  test('the guard reads plural branches, not just plain strings', () {
    const leaky = '{n, plural, one{مهمة واحدة} other{3 مهام}}';
    expect(RegExp(r'[0-9]').hasMatch(userVisibleText(leaky)), isTrue);
    const clean = '{n, plural, one{مهمة واحدة} few{٣ مهام} other{مهمة}}';
    final text = userVisibleText(clean);
    expect(RegExp(r'[A-Za-z0-9]').hasMatch(text), isFalse, reason: text);
    expect(text, contains('٣ مهام'));
  });

  testWidgets('Arabic getters render Arabic-Indic digits', (t) async {
    late BuildContext context;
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
    final l = AppLocalizations.of(context)!;
    final texts = [
      l.minutes(context.num(10)),
      l.planDescription(context.num(40)),
      l.progress(context.num(1), context.num(13)),
      l.dueTasks(context.num(13)),
      l.sessionProgress(context.num(0), context.num(3)),
    ];
    for (final text in texts) {
      expect(latin.hasMatch(text), isFalse, reason: text);
      expect(RegExp('[٠-٩]').hasMatch(text), isTrue, reason: text);
    }
    expect(l.minutes(context.num(10)), contains('١٠'));
    expect(l.dueTasks(context.num(13)), contains('١٣'));
  });
}
