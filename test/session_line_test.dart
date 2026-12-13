import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'render_harness.dart';

const _boundary = ValueKey('capture');

/// The session counter sits above the rows and is the first number a person
/// reads on the plan, so both of its states are read back as rendered text.
Future<List<String>> _open(WidgetTester t) async {
  t.binding.platformDispatcher.localeTestValue = const Locale('ar');
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
  await SharedPreferencesAsync().setString(
    'rotation.v1',
    jsonEncode({
      'last': <String, int>{},
      'disabled': <String>[],
      'packs': <String, List<String>>{},
      'deferred': <String, int>{},
    }),
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
      ],
      child: const RepaintBoundary(key: _boundary, child: CleaningApp()),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(find.text('١٠ دقائق'));
  await t.pumpAndSettle();
  await t.tap(find.text('التنظيف الدوري'));
  await t.pumpAndSettle();
  final tiles = find.byType(CheckboxListTile);
  return [
    for (var i = 0; i < tiles.evaluate().length; i++)
      ((t.widget<CheckboxListTile>(tiles.at(i)).title! as Text).data)!,
  ];
}

String _sessionLine(WidgetTester t) {
  for (final w in t.widgetList<Text>(find.byType(Text))) {
    final d = w.data;
    // The isolate marks around each number are invisible on screen; strip them
    // so the assertions read the sentence a person sees.
    final plain = d?.replaceAll('\u2066', '').replaceAll('\u2069', '');
    if (plain != null &&
        (plain.contains('أنجزت') || plain.contains('لم تبدأ'))) {
      return plain;
    }
  }
  fail('no session counter on the plan');
}

void main() {
  setUpAll(loadAppFonts);
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('at zero the counter says it in words, with no zero glyph', (
    t,
  ) async {
    final titles = await _open(t);
    final total = titles.length;
    final line = _sessionLine(t);
    // ٠ is a single dot: printed at the head of this line it read as a bullet
    // and the count disappeared. At zero the line carries no numeral at all
    // beyond the total.
    expect(line, startsWith('لم تبدأ بعد'));
    expect(line, contains('من أصل'));
    expect(RegExp('[٠-٩]').allMatches(line).length, 1, reason: line);
    expect(line.contains('٠'), isFalse, reason: line);
    expect(total, greaterThan(0));
    final image = await t.runAsync(
      () => capture(t, 'cleaning-session-zero-ar.png', key: _boundary),
    );
    image!.dispose();
  });

  testWidgets('one done reads as a count of the whole', (t) async {
    await _open(t);
    final first = find.byType(CheckboxListTile).first;
    await t.tap(first);
    await t.pumpAndSettle();
    final line = _sessionLine(t);
    expect(line, startsWith('أنجزت ١ من أصل'));
    expect(RegExp('[٠-٩]').allMatches(line).length, 2, reason: line);
    final image = await t.runAsync(
      () => capture(t, 'cleaning-session-one-ar.png', key: _boundary),
    );
    image!.dispose();
  });
}
