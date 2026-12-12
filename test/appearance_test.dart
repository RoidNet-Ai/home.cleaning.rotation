import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/l10n/app_localizations.dart';
import 'package:home_cleaning_rotation/main.dart';
import 'package:home_cleaning_rotation/rotation.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Future<void> shot(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('VISUAL_QA')) return;
  final render = t.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('capture')),
  );
  final image = await render.toImage(pixelRatio: 1.55);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('/downloads/$name').writeAsBytesSync(png!.buffer.asUint8List());
  image.dispose();
}

Future<void> pumpApp(WidgetTester t, Size size, {String locale = 'ar'}) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.binding.platformDispatcher.localeTestValue = Locale(locale);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.binding.platformDispatcher.clearLocaleTestValue);
  final rooms = readRooms(File('assets/checklists.json').readAsStringSync());
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        catalogProvider.overrideWith((ref) async => rooms),
        prefsProvider.overrideWithValue(SharedPreferencesAsync()),
      ],
      child: const RepaintBoundary(
        key: ValueKey('capture'),
        child: CleaningApp(),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    for (final (family, file) in [
      ('Almarai', File('assets/fonts/Almarai-Regular.ttf')),
      ('Almarai', File('assets/fonts/Almarai-Bold.ttf')),
      ('Almarai', File('assets/fonts/Almarai-ExtraBold.ttf')),
    ]) {
      final loader = FontLoader(family)
        ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await loader.load();
    }
  });

  testWidgets('dark appearance is free and remembered', (t) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(SharedPreferencesAsync())],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            locale: const Locale('ar'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: buildTheme(Brightness.light, arabic: true),
            darkTheme: buildTheme(Brightness.dark, arabic: true),
            themeMode: switch (ref.watch(appearanceProvider)) {
              'light' => ThemeMode.light,
              'dark' => ThemeMode.dark,
              _ => ThemeMode.system,
            },
            home: const RepaintBoundary(
              key: ValueKey('capture'),
              child: SettingsPage(),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('غامق'));
    await t.pumpAndSettle();
    expect(
      Theme.of(t.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );
    final saved = await SharedPreferencesAsync().getString(
      'app.appearance',
    );
    expect(saved, 'dark');
    await t.runAsync(() => shot(t, 'cleaning-settings-dark-ar.png'));
    await t.tap(find.text('فاتح'));
    await t.pumpAndSettle();
    expect(
      Theme.of(t.element(find.byType(Scaffold).first)).brightness,
      Brightness.light,
    );
  });

  testWidgets('landscape phone shows the rooms and the plan without overflow', (
    t,
  ) async {
    await pumpApp(t, const Size(844, 390));
    expect(find.text('كم عندك من وقت للتنظيف؟'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-room-kitchen')), findsOneWidget);
    await t.runAsync(() => shot(t, 'cleaning-landscape-ar.png'));
    await t.tap(find.text('١٠ دقيقة'));
    await t.pumpAndSettle();
    await t.tap(find.text('التنظيف الدوري'));
    await t.pumpAndSettle();
    expect(find.text('المطبخ'), findsOneWidget);
    await t.drag(find.byType(ListView).first, const Offset(0, -260));
    await t.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
