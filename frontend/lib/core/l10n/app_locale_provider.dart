import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';

/// Reactive controller for the user's selected application UI locale.
///
/// Emits `null` when set to `'system'` so `MaterialApp.router` follows the OS locale.
class AppLocaleNotifier extends StateNotifier<Locale?> {
  final Ref _ref;

  AppLocaleNotifier(this._ref)
      : super(resolveFlutterLocale(_ref.read(userPreferencesProvider).appLocale)) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      final resolved = resolveFlutterLocale(next.appLocale);
      if (state != resolved) {
        state = resolved;
      }
    });
  }

  void setLocaleCode(String localeCode) {
    final normalized = parseAppLocaleCode(localeCode);
    state = resolveFlutterLocale(normalized);
    _ref.read(userPreferencesProvider.notifier).setAppLocale(normalized);
  }
}

final appLocaleProvider = StateNotifierProvider<AppLocaleNotifier, Locale?>((ref) {
  return AppLocaleNotifier(ref);
});
