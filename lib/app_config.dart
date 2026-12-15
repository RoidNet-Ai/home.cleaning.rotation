import 'package:material_ui/material_ui.dart';

abstract final class AppConfig {
  static const nameEn = 'Room-by-Room Cleaning';
  static const nameAr = 'جدول تنظيف البيت';
  static const packageName = 'com.roidnet.home.cleaning.rotation';
  static const packageSuffix = 'home.cleaning.rotation';
  static const seed = Color(0xFF233751);
  static const pageWidth = 590.0;
  static const pagePadding = 22.0;
  static const localeKey = 'app.locale';
  static const appearanceKey = 'app.appearance';
  static final terms = Uri.https(
    'roidnet-ai.github.io',
    '/roidnet-dashboard/legal/app-terms.html',
    {'utm_source': packageSuffix},
  );
  static final portfolioPrivacy = Uri.https(
    'roidnet-ai.github.io',
    '/roidnet-dashboard/legal/app-privacy.html',
    {'utm_source': packageSuffix},
  );
}
