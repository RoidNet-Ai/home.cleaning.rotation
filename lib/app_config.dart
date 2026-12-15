import 'package:material_ui/material_ui.dart';

abstract final class AppConfig {
  static const nameEn = 'Room-by-Room Cleaning';
  static const nameAr = 'جدول تنظيف البيت';
  static const packageName = 'com.roidnet.home.cleaning.rotation';
  static const packageSuffix = 'home.cleaning.rotation';
  static const developerName = 'RoidNet';
  // Fresh, clean identity: deep teal on warm cream, distinct from siblings.
  static const seed = Color(0xFF0E7C6B);
  static const pageWidth = 590.0;
  static const pagePadding = 22.0;
  static const localeKey = 'app.locale';
  static const appearanceKey = 'app.appearance';
  static const contactEmail = 'info@roidnet.com';
  static const contactPhone = '+905510185488';
  static const whatsappNumber = '+963933025098';
  static const appStoreId = '';

  static Uri _utm(String path) =>
      Uri.https('roidnet.com', path, {'utm_source': packageSuffix});
  static Uri get terms => _utm('/links/app-terms.html');
  static Uri get portfolioPrivacy => _utm('/links/app-privacy.html');
  static Uri get ourApps => _utm('/links/apps.html');
  static Uri get whatsappChannel => _utm('/l/wa-channel/');
  static Uri get website => _utm('/');
  static Uri get playStore => Uri.https('play.google.com', '/store/apps/details', {
    'id': packageName,
    'utm_source': packageSuffix,
  });
  static Uri whatsappChat(String message) => Uri.https(
    'wa.me',
    '/${whatsappNumber.replaceAll('+', '')}',
    {'text': message},
  );
}
