import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n_guard.dart';

/// Guards the rule that Arabic UI never shows Latin digits.
void main() {
  final arabic = jsonDecode(
    File('lib/l10n/app_ar.arb').readAsStringSync(),
  ) as Map<String, dynamic>;
  final latin = RegExp(r'[0-9]');

  test(
    'no Arabic UI string contains a Latin digit or a Latin decimal mark',
    () {
      final offenders = <String>[];
      final latinDot = RegExp('[٠-٩]\\.[٠-٩]');
      expect(
        arabic.entries,
        isNotEmpty,
        reason: 'the subject of this test must not be empty, or it passes over nothing',
      );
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
    },
  );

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
      l.minutes(context.num(10), 10),
      l.planDescription(l.minutes(context.num(40), 40)),
      l.progress(context.num(1), context.num(13)),
      l.dueTasks(context.num(13)),
      l.sessionProgress(context.num(1), context.num(3)),
      l.sessionProgressNone(context.num(3)),
    ];
    for (final text in texts) {
      expect(latin.hasMatch(text), isFalse, reason: text);
      expect(RegExp('[٠-٩]').hasMatch(text), isTrue, reason: text);
    }
    expect(l.minutes(context.num(10), 10), contains('١٠'));
    // The noun has to change with the number: one, two, three and eleven each
    // take a different form in Arabic, and a fixed noun is wrong at most of
    // them.
    expect(l.minutes('١', 1), contains('دقيقة'));
    expect(l.minutes('٢', 2), contains('دقيقتان'));
    expect(l.minutes('٣', 3), contains('دقائق'));
    expect(l.minutes('١١', 11), contains('دقيقة'));
    expect(l.minutes('١٠٠', 100), contains('دقيقة'));
    // A remainder is not the number itself: 101 is not one and 102 is not the
    // dual, but 103 takes the few form because its last two digits do.
    expect(l.minutes('١٠١', 101), contains('دقيقة'));
    expect(l.minutes('١٠٢', 102), contains('دقيقة'));
    expect(l.minutes('١٠٣', 103), contains('دقائق'));
    expect(l.minutes('١١١', 111), contains('دقيقة'));
    expect(l.tasksShort('١', 1), contains('مهمة'));
    expect(l.tasksShort('٢', 2), contains('مهمتان'));
    expect(l.tasksShort('٣', 3), contains('مهام'));
    expect(l.tasksShort('١١', 11), contains('مهمة'));
    expect(l.tasksShort('١٠٠', 100), contains('مهمة'));
    expect(l.dueTasks(context.num(13)), contains('١٣'));
  });

  test('no Arabic sentence from an asset carries a Latin digit', () {
    // Content that comes from a JSON file never passes through the digit
    // formatter, so the only place to catch it is the file itself. This is the
    // shape of a defect found in another app: a number in an asset, rendered
    // raw, in the middle of an Arabic sentence.
    final arabicLetters = RegExp(r'[\u0600-\u06FF]');
    final offenders = <String>[];
    for (final path in ['assets/checklists.json']) {
      final strings = <String>[];
      void walk(Object? node) {
        if (node is String) {
          strings.add(node);
        } else if (node is List) {
          expect(
            node,
            isNotEmpty,
            reason: 'the subject of this test must not be empty, or it passes over nothing',
          );
          for (final item in node) {
            walk(item);
          }
        } else if (node is Map) {
          for (final entry in node.entries) {
            walk(entry.value);
          }
        }
      }

      walk(jsonDecode(File(path).readAsStringSync()));
      for (final value in strings) {
        if (arabicLetters.hasMatch(value) && latin.hasMatch(value)) {
          offenders.add('$path: $value');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Latin digits in Arabic content: $offenders',
    );
  });

  test('the asset check catches a Latin digit when one is planted', () {
    final arabicLetters = RegExp(r'[\u0600-\u06FF]');
    expect(arabicLetters.hasMatch('صفحة 2 من 4'), isTrue);
    expect(latin.hasMatch('صفحة 2 من 4'), isTrue);
    expect(latin.hasMatch('assets/samples/iqama-1.jpg'), isTrue);
    expect(arabicLetters.hasMatch('assets/samples/iqama-1.jpg'), isFalse);
  });
}
