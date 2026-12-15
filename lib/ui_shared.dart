import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_config.dart';
import 'l10n/app_localizations.dart';

/// A count written inside a sentence. Arabic does not put a numeral on the
/// singular: one task is مهمة واحدة, not 1 مهمة, and one minute is دقيقة واحدة.
/// Every other count keeps the numeral and the ICU form the table carries.
String tasksLabel(BuildContext context, int n) =>
    n == 1 ? context.l.oneTask : context.l.tasksShort(context.num(n), n);

String minutesLabel(BuildContext context, int n) =>
    n == 1 ? context.l.oneMinute : context.l.minutes(context.num(n), n);

/// How far into a room's session the person is. At zero the line says it in
/// words instead of printing a bare 0.
String sessionProgressLabel(BuildContext context, int done, int total) =>
    done == 0
    ? context.l.sessionProgressNone(context.num(total))
    : context.l.sessionProgress(context.num(done), context.num(total));

final prefsProvider = Provider<SharedPreferencesAsync>(
  (ref) => SharedPreferencesAsync(),
);
final languageProvider = NotifierProvider<AppLanguage, String>(AppLanguage.new);

class AppLanguage extends Notifier<String> {
  @override
  String build() =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'en'
      ? 'en'
      : 'ar';

  Future<void> restore() async {
    try {
      final code = await ref.read(prefsProvider).getString(AppConfig.localeKey);
      if (ref.mounted && (code == 'ar' || code == 'en')) state = code!;
    } catch (_) {
      // The current session remains usable without persistent settings.
    }
  }

  Future<void> select(String code) async {
    state = code;
    try {
      await ref.read(prefsProvider).setString(AppConfig.localeKey, code);
    } catch (_) {
      // Keep the user's language for this session.
    }
  }
}

final appearanceProvider = NotifierProvider<AppAppearance, String>(
  AppAppearance.new,
);

/// System, light or dark. Free for everyone, and remembered between launches.
class AppAppearance extends Notifier<String> {
  @override
  String build() => 'system';

  Future<void> restore() async {
    try {
      final saved = await ref
          .read(prefsProvider)
          .getString(AppConfig.appearanceKey);
      if (ref.mounted && (saved == 'light' || saved == 'dark')) state = saved!;
    } catch (_) {
      // The current session remains usable without persistent settings.
    }
  }

  Future<void> select(String mode) async {
    state = mode;
    try {
      await ref.read(prefsProvider).setString(AppConfig.appearanceKey, mode);
    } catch (_) {
      // Keep the choice for this session.
    }
  }
}

/// Latin digits (0-9) in every language, Arabic included: Muhammad's rule
/// for all apps. Store-formatted prices can arrive with Arabic-Indic or
/// Extended Arabic-Indic digits depending on the store locale, so every
/// price string is normalised through [latinDigits] before it is shown.
String latinDigits(String text) => text.replaceAllMapped(
  RegExp('[\u0660-\u0669\u06f0-\u06f9]'),
  (m) => '${m[0]!.codeUnitAt(0) % 16}',
);

extension Digits on BuildContext {
  bool get isArabic => Localizations.localeOf(this).languageCode == 'ar';

  /// Always Latin digits, whatever the UI language.
  String num(int value) => '$value';
}

extension L10n on BuildContext {
  AppLocalizations get l => AppLocalizations.of(this)!;
}

/// The status bar sits on the app's own surface, so its icons must be chosen
/// from that colour rather than from the app bar's. Guessing from a transparent
/// or theme-default bar colour is how light icons end up on a cream background.
SystemUiOverlayStyle overlayStyleFor(Color surface) {
  final dark = surface.computeLuminance() > 0.5;
  final icons = dark ? Brightness.dark : Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: surface,
    statusBarIconBrightness: icons,
    // iOS reports the opposite: the brightness of the bar itself.
    statusBarBrightness: dark ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: surface,
    systemNavigationBarIconBrightness: icons,
  );
}

ThemeData buildTheme(Brightness brightness, {bool arabic = false}) {
  final dark = brightness == Brightness.dark;
  final colors =
      ColorScheme.fromSeed(
        seedColor: AppConfig.seed,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFF7FD1C0) : const Color(0xFF0E7C6B),
        onPrimary: dark ? const Color(0xFF06332B) : Colors.white,
        surface: dark ? const Color(0xFF241C18) : const Color(0xFFFFFAF1),
        onSurface: dark ? const Color(0xFFF2E2D6) : const Color(0xFF362D23),
        surfaceContainerHigh: dark
            ? const Color(0xFF362722)
            : const Color(0xFFF3E2CE),
        secondaryContainer: dark
            ? const Color(0xFF49372A)
            : const Color(0xFFECD5BD),
        onSecondaryContainer: dark
            ? const Color(0xFFF6D9C2)
            : const Color(0xFF4D3226),
        tertiaryContainer: dark
            ? const Color(0xFF634033)
            : const Color(0xFFEAC1AA),
        onTertiaryContainer: dark
            ? const Color(0xFFFBE4D5)
            : const Color(0xFF673324),
        outlineVariant: dark
            ? const Color(0xFF6A4C3F)
            : const Color(0xFFD5BBA1),
      );
  final base = ThemeData(
    useMaterial3: true,
    // English is named too, not left to the device. A null family means the
    // platform picks, so a capture (or a phone) would stand in a system face
    // and hide whatever the app actually draws.
    fontFamily: arabic ? 'Almarai' : 'NotoLatin',
    fontFamilyFallback: arabic ? const ['NotoLatin'] : const ['Almarai'],
    colorScheme: colors,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(24));
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontSize: 34,
        fontWeight: FontWeight.w800,
        height: 1.25,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        fontSize: 18,
        height: 1.5,
      ),
    ),
    scaffoldBackgroundColor: colors.surface,
    cardTheme: CardThemeData(shape: shape, elevation: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
      systemOverlayStyle: overlayStyleFor(colors.surface),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 60),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 60),
        shape: shape,
      ),
    ),
    // Slim bottom bar: 64dp instead of the default 80dp, smaller icons
    // and labels, still a comfortable touch target. The banner sits
    // fully above it, so the pair takes far less of the screen.
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: colors.onSurface,
        ),
      ),
      iconTheme: const WidgetStatePropertyAll(IconThemeData(size: 22)),
    ),
  );
}

class FocusPage extends StatelessWidget {
  const FocusPage({
    super.key,
    required this.title,
    required this.children,
    this.eyebrow,
    this.description,
    this.actions,
    this.headerActions,
    this.icon,
    this.back,
  });
  final String title;
  final String? eyebrow, description;
  final IconData? icon;
  final List<Widget> children;
  final List<Widget>? actions, headerActions;
  final VoidCallback? back;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: back == null ? null : BackButton(onPressed: back),
        title: Text(title, style: theme.textTheme.titleLarge),
        actions: headerActions,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppConfig.pageWidth),
            child: Column(
              children: [
                // The content takes the height it needs and no more, so a
                // short page does not leave a dead band between its last line
                // and the action bar. When the content is taller than the
                // screen the list fills it and scrolls, and the bar stays put.
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppConfig.pagePadding,
                        16,
                        AppConfig.pagePadding,
                        24,
                      ),
                      child: ConstrainedBox(
                        // Short pages (paywall, policy) sit centred instead of
                        // leaving a dead empty band above the pinned actions;
                        // long pages grow past the viewport and scroll.
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight - 40,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                      if (icon != null)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: IconBadge(icon!),
                        ),
                      if (eyebrow != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          eyebrow!,
                          style: theme.textTheme.labelLarge!.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        title,
                        style: theme.textTheme.headlineMedium!.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.22,
                        ),
                      ),
                      if (description != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          description!,
                          style: theme.textTheme.bodyLarge!.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.48,
                          ),
                        ),
                      ],
                            const SizedBox(height: 24),
                            ...children,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (actions != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppConfig.pagePadding,
                      8,
                      AppConfig.pagePadding,
                      12,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: actions!,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A "goes somewhere" chevron that points the way the language reads: left in
/// Arabic, right in English. A hardcoded one is wrong in exactly one language.
Widget forwardChevron(BuildContext context) => Icon(
  Directionality.of(context) == TextDirection.rtl
      ? Icons.chevron_left
      : Icons.chevron_right,
);

class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.hint,
    required this.onTap,
  });
  final IconData icon;
  final String title, hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              IconBadge(icon),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hint,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left
                    : Icons.chevron_right,
                color: colors.onSurfaceVariant,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key});
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Icon(icon, color: colors.onPrimaryContainer, size: 26),
    );
  }
}

class PolicyPage extends StatelessWidget {
  const PolicyPage({super.key, required this.terms});
  final bool terms;
  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return FocusPage(
      title: terms ? l.terms : l.privacy,
      icon: terms ? Icons.description_outlined : Icons.lock_outline,
      children: [
        Text(
          terms ? l.termsBody : l.privacyBody,
          style: Theme.of(context).textTheme.bodyLarge!.copyWith(height: 1.58),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () async {
            final uri = terms ? AppConfig.terms : AppConfig.portfolioPrivacy;
            bool opened = false;
            try {
              opened = await launchUrl(
                uri,
                mode: LaunchMode.externalApplication,
              );
            } catch (_) {
              /* Leave the in-app copy available. */
            }
            if (!opened && context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(l.cannotOpen)));
            }
          },
          icon: const Icon(Icons.open_in_new),
          label: Text(terms ? l.fullTerms : l.portfolioPrivacy),
        ),
      ],
    );
  }
}

/// The day's real numbers, counted from what was actually marked done.
class TodaySummary extends StatelessWidget {
  const TodaySummary({
    super.key,
    required this.tasks,
    required this.minutes,
    required this.rooms,
  });
  final int tasks, minutes, rooms;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = context.l;
    // The number owns its own line and outweighs its label.
    Widget stat(int value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            '\u2066${context.num(value)}\u2069',
            style: theme.textTheme.headlineMedium!.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.primary,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium!.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          // The label is a heading, not a count phrase: the numeral above it
          // never agrees with it, so no plural branch is involved and two reads
          // "2" over "المهام" instead of stuttering "2 مهمتان".
          stat(tasks, l.unitTasks),
          stat(minutes, l.unitMinutes),
          stat(rooms, l.unitRooms),
        ],
      ),
    );
  }
}
