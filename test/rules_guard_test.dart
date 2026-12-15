import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cleaning_rotation/app_config.dart';
import 'package:home_cleaning_rotation/ui_shared.dart';

/// Permanent guard for Muhammad's fleet rules: Latin digits everywhere,
/// no visible phone number (Turkish or any other), and only the approved
/// RoidNet-skill WhatsApp ready message. The same checks run in CI via
/// tools/rules_guard.py; this test keeps them inside `flutter test` too.
void main() {
  final eastern = RegExp('[\\u0660-\\u0669\\u06f0-\\u06f9]');
  // Built in pieces so this test does not itself carry the banned number.
  final turkish = '+${90}5510185488';
  final phone = RegExp(r'\+\d[\d ]{9,}\d');

  Iterable<File> scanned() sync* {
    for (final root in ['lib', 'fastlane/metadata', 'tool']) {
      final dir = Directory(root);
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is File &&
            RegExp(r'\.(dart|arb|json|txt|md|sh|xml|plist)$')
                .hasMatch(entity.path)) {
          yield entity;
        }
      }
    }
    final content = File('assets/checklists.json');
    if (content.existsSync()) yield content;
  }

  test('no eastern Arabic digits in lib, ARB, content or listings', () {
    for (final file in scanned()) {
      final text = file.readAsStringSync();
      expect(
        eastern.hasMatch(text),
        isFalse,
        reason: '${file.path} contains an eastern Arabic digit',
      );
    }
  });

  test('no Turkish or otherwise visible phone number in the UI', () {
    for (final file in scanned()) {
      for (final line in file.readAsLinesSync()) {
        expect(
          line.replaceAll(' ', '').contains(turkish),
          isFalse,
          reason: '${file.path}: Turkish number must not appear',
        );
        for (final match in phone.allMatches(line)) {
          final allowed =
              file.path.endsWith('lib/app_config.dart') &&
              line.contains('whatsappNumber');
          expect(
            allowed,
            isTrue,
            reason: '${file.path}: visible phone ${match.group(0)}',
          );
        }
        expect(line.contains('contactPhone'), isFalse, reason: file.path);
      }
    }
  });

  test('WhatsApp button uses the approved skill message, no shown number',
      () {
    final ar = AppConfig.getWhatsappUrl('ar');
    expect(ar.host, 'wa.me');
    expect(ar.path, '/${AppConfig.whatsappNumber.replaceAll('+', '')}');
    expect(
      ar.queryParameters['text'],
      'السلام عليكم، أنا قادم من تطبيق (${AppConfig.nameAr}) '
      'وأرغب في الاستفسار عن خدمات تطوير التطبيقات مخصصة.',
    );
    final en = AppConfig.getWhatsappUrl('en');
    expect(
      en.queryParameters['text'],
      'Hello, I am coming from (${AppConfig.nameEn}) app and I want to '
      'inquire about custom app development services.',
    );
    expect(ar.toString().contains(turkish), isFalse);
  });

  test('latinDigits normalises store prices to Latin digits', () {
    expect(latinDigits('\u0663 \u0665'), '3 5');
    expect(latinDigits('\u06f1\u06f5'), '15');
    expect(latinDigits('\$19.99'), '\$19.99');
  });
}
