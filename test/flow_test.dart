import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const boundary = ValueKey('capture');
const writePreviews = bool.fromEnvironment('VISUAL_QA');
Future<void> shot(WidgetTester t, String name) async {
  if (!writePreviews) return;
  final render = t.renderObject<RenderRepaintBoundary>(find.byKey(boundary));
  final image = await render.toImage(pixelRatio: 1.55);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('/downloads/$name').writeAsBytesSync(png!.buffer.asUint8List());
  image.dispose();
}

void main() {
  setUpAll(() async {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    final material = flutterRoot == null
        ? null
        : File(
            '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          );
    final fonts = <(String, File)>[
      ('Almarai', File('assets/fonts/Almarai-Regular.ttf')),
      ('Almarai', File('assets/fonts/Almarai-Bold.ttf')),
      ('Almarai', File('assets/fonts/Almarai-ExtraBold.ttf')),
      ('NotoLatin', File('assets/fonts/NotoSans-Regular.ttf')),
      ('NotoLatin', File('assets/fonts/NotoSans-Bold.ttf')),
      if (material != null && material.existsSync())
        ('MaterialIcons', material),
    ];
    for (final (family, file) in fonts) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await loader.load();
    }
  });
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('English 10 minute routine persists what was checked and rotates', (
    t,
  ) async {
    await t.view.resetAndSetSize();
    t.binding.platformDispatcher.localeTestValue = const Locale('en');
    addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
    final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
    final prefs = SharedPreferencesAsync();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith((ref) async => rooms),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: const CleaningApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('How much time do you have?'), findsOneWidget);
    expect(find.text('Explore Pro'), findsNothing);
    await t.tap(find.text('10 min'));
    await t.pumpAndSettle();
    await t.tap(find.text('Routine rotation'));
    await t.pumpAndSettle();
    expect(find.text('Kitchen'), findsOneWidget);
    final first = find.byType(CheckboxListTile).first;
    await t.tap(first);
    await t.pumpAndSettle();
    expect(find.text('1 of 3 checked'), findsOneWidget);
    await t.tap(find.text('Finish for today'));
    await t.pumpAndSettle();
    expect(find.text('Done for today'), findsOneWidget);
    await t.tap(find.text('Explore Pro'));
    await t.pumpAndSettle();
    expect(
      find.text(
        'Purchases aren’t available yet. You can keep using the free features.',
      ),
      findsOneWidget,
    );
    expect(find.text('Continue for free'), findsOneWidget);
    expect(find.textContaining('Continue with'), findsNothing);
    await t.tap(find.text('Continue for free'));
    await t.pumpAndSettle();
    expect(find.text('Done for today'), findsOneWidget);

    var read = await prefs.getString(RotationStore.storageKey);
    expect(RotationData.decode(read).last.keys, ['kitchen.1']);
    await t.tap(find.text('Back to start'));
    await t.pumpAndSettle();
    await t.tap(find.text('10 min'));
    await t.pumpAndSettle();
    await t.tap(find.text('Routine rotation'));
    await t.pumpAndSettle();
    expect(find.text('Bathroom'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Arabic compact screens and pack navigation; capture actual frames',
    (t) async {
      await t.view.resetAndSetSize();
      t.binding.platformDispatcher.localeTestValue = const Locale('ar');
      addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
      final rooms = readRooms(
        File('assets/checklists.json').readAsStringSync(),
      );
      await t.pumpWidget(
        ProviderScope(
          overrides: [catalogProvider.overrideWith((ref) async => rooms)],
          child: const RepaintBoundary(key: boundary, child: CleaningApp()),
        ),
      );
      await t.pumpAndSettle();
      expect(
        Directionality.of(t.element(find.text('قدّيش عندك وقت للتنظيف؟'))),
        TextDirection.rtl,
      );
      expect(
        Theme.of(
          t.element(find.byType(Scaffold).first),
        ).textTheme.headlineMedium?.fontFamily,
        'Almarai',
      );
      expect(find.text('قوائم للمناسبات'), findsNothing);
      expect(find.text('غرف بيتك'), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNWidgets(2));
      await t.runAsync(() => shot(t, 'cleaning-home-ar.png'));
      await t.tap(find.text('10 دقيقة'));
      await t.pumpAndSettle();
      await t.tap(find.text('التنظيف الدوري'));
      await t.pumpAndSettle();
      expect(find.text('المطبخ'), findsOneWidget);
      await t.runAsync(() => shot(t, 'cleaning-plan-ar.png'));
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('قوائم للمناسبات'));
      await t.tap(find.text('قوائم للمناسبات'));
      await t.pumpAndSettle();
      await t.tap(find.text('قبل وصول الضيوف · المدخل والجلوس'));
      await t.pumpAndSettle();
      await t.tap(find.text('تابع هذه القائمة'));
      await t.pumpAndSettle();
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      expect(t.takeException(), isNull);
    },
  );
}

extension on TestFlutterView {
  Future<void> resetAndSetSize() async {
    physicalSize = const Size(390, 844);
    devicePixelRatio = 1;
    addTearDown(resetPhysicalSize);
    addTearDown(resetDevicePixelRatio);
  }
}
