import 'package:flutter/widgets.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

/// Metadata describing an app-supported UI language option.
class AppLocaleOption {
  final String code;
  final String nativeName;
  final String englishName;
  final Locale locale;

  const AppLocaleOption({
    required this.code,
    required this.nativeName,
    required this.englishName,
    required this.locale,
  });

  String get bcp47Tag => locale.toLanguageTag();
}

/// Sentinel value indicating the app should follow the operating system locale.
const String kSystemAppLocaleCode = 'system';

/// Tier 1 languages selected for top global anime markets.
const List<AppLocaleOption> kAppLocaleOptions = [
  AppLocaleOption(
    code: 'en',
    nativeName: 'English',
    englishName: 'English',
    locale: Locale('en'),
  ),
  AppLocaleOption(
    code: 'ja',
    nativeName: '日本語',
    englishName: 'Japanese',
    locale: Locale('ja'),
  ),
  AppLocaleOption(
    code: 'es',
    nativeName: 'Español',
    englishName: 'Spanish',
    locale: Locale('es'),
  ),
  AppLocaleOption(
    code: 'pt_BR',
    nativeName: 'Português (Brasil)',
    englishName: 'Portuguese (Brazil)',
    locale: Locale('pt', 'BR'),
  ),
  AppLocaleOption(
    code: 'fr',
    nativeName: 'Français',
    englishName: 'French',
    locale: Locale('fr'),
  ),
  AppLocaleOption(
    code: 'hi',
    nativeName: 'हिन्दी',
    englishName: 'Hindi',
    locale: Locale('hi'),
  ),
];

/// Normalizes persisted or remote locale strings into a valid app locale code.
String parseAppLocaleCode(String? raw) {
  if (raw == null) return kSystemAppLocaleCode;
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == kSystemAppLocaleCode) {
    return kSystemAppLocaleCode;
  }
  final normalized = trimmed.replaceAll('-', '_').toLowerCase();
  if (normalized == 'pt' || normalized == 'pt_br') return 'pt_BR';
  for (final opt in kAppLocaleOptions) {
    if (opt.code.toLowerCase() == normalized ||
        opt.locale.languageCode.toLowerCase() == normalized) {
      return opt.code;
    }
  }
  return kSystemAppLocaleCode;
}

/// Returns the explicit [Locale] for `MaterialApp.locale`, or `null` for system default.
Locale? resolveFlutterLocale(String appLocaleCode) {
  final code = parseAppLocaleCode(appLocaleCode);
  if (code == kSystemAppLocaleCode) return null;
  return findLocaleOption(code)?.locale;
}

/// Finds the matching [AppLocaleOption] for a supported code, or null if `'system'`/unknown.
AppLocaleOption? findLocaleOption(String appLocaleCode) {
  final code = parseAppLocaleCode(appLocaleCode);
  if (code == kSystemAppLocaleCode) return null;
  for (final opt in kAppLocaleOptions) {
    if (opt.code == code) return opt;
  }
  return null;
}

/// Resolves the active [AppLocaleOption] given user preference and OS locale.
AppLocaleOption resolveEffectiveLocaleOption(
  String appLocaleCode,
  Locale systemLocale,
) {
  final explicit = findLocaleOption(appLocaleCode);
  if (explicit != null) return explicit;

  final sysLang = systemLocale.languageCode.toLowerCase();
  if (sysLang == 'pt') {
    return kAppLocaleOptions.firstWhere((o) => o.code == 'pt_BR');
  }
  for (final opt in kAppLocaleOptions) {
    if (opt.locale.languageCode.toLowerCase() == sysLang) {
      return opt;
    }
  }
  return kAppLocaleOptions.first;
}

/// Resolves a standards-compliant BCP-47 tag (e.g., `en`, `ja`, `pt-BR`) for HTTP headers.
String resolveAcceptLanguageTag(String appLocaleCode, Locale systemLocale) {
  return resolveEffectiveLocaleOption(appLocaleCode, systemLocale).bcp47Tag;
}

/// Safe non-null localization accessor for widgets and error fallbacks.
extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n =>
      AppLocalizations.of(this) ?? lookupAppLocalizations(const Locale('en'));
}
