import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads every font the app draws with. MaterialIcons is required: a render
/// without it shows empty squares, which must fail loudly instead of shipping.
Future<void> loadAppFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = root == null
      ? null
      : File(
          '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        );
  if (icons == null || !icons.existsSync()) {
    fail(
      'MaterialIcons is missing (FLUTTER_ROOT=$root). A screenshot rendered '
      'now would show empty squares.',
    );
  }
  for (final (family, file) in [
    ('Almarai', File('assets/fonts/Almarai-Regular.ttf')),
    ('Almarai', File('assets/fonts/Almarai-Bold.ttf')),
    ('Almarai', File('assets/fonts/Almarai-ExtraBold.ttf')),
    ('NotoLatin', File('assets/fonts/NotoSans-Regular.ttf')),
    ('NotoLatin', File('assets/fonts/NotoSans-Bold.ttf')),
    ('MaterialIcons', icons),
  ]) {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }
}

/// Captures a repaint boundary to /downloads. Returns the image so the caller
/// can prove the pixels are real.
Future<ui.Image> capture(
  WidgetTester t,
  String name, {
  Key key = const ValueKey('capture'),
}) async {
  final render = t.renderObject<RenderRepaintBoundary>(find.byKey(key));
  final image = await render.toImage(pixelRatio: 1.55);
  if (const bool.fromEnvironment('VISUAL_QA')) {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('/downloads/$name').writeAsBytesSync(png!.buffer.asUint8List());
  }
  return image;
}

/// Fails when icons render as the font's .notdef box, which is what an
/// unloaded icon font produces: every icon becomes the same hollow square.
/// Distinct icons must therefore produce distinct ink, and none may be blank.
Future<void> expectIconsDrawn(WidgetTester t, List<IconData> icons) async {
  final masks = <String, String>{};
  for (final icon in icons) {
    final key = ValueKey('icon-probe-${icon.codePoint}');
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: Container(
              color: const Color(0xFFFFFFFF),
              padding: const EdgeInsets.all(8),
              child: Icon(icon, size: 64, color: const Color(0xFF000000)),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final image = await t.runAsync(
      () => capture(t, 'icon-probe.png', key: key),
    );
    final data = await t.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    final width = image!.width;
    final height = image.height;
    image.dispose();
    final bytes = data!.buffer.asUint8List();
    final mask = StringBuffer();
    var ink = 0;
    for (var i = 0; i < bytes.length; i += 4) {
      final dark = bytes[i] < 128;
      if (dark) ink++;
      mask.write(dark ? '1' : '0');
    }
    final coverage = ink / (width * height);
    expect(
      coverage,
      greaterThan(0.02),
      reason: 'Icon ${icon.codePoint} drew almost nothing.',
    );
    expect(
      coverage,
      lessThan(0.9),
      reason: 'Icon ${icon.codePoint} covered the whole box.',
    );
    masks[icon.codePoint.toString()] = mask.toString();
  }
  expect(
    masks.values.toSet().length,
    masks.length,
    reason: 'Two icons rendered identically: the icon font is not resolving.',
  );
}
