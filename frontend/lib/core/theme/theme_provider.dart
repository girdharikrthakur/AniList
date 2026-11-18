import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/theme/app_colors.dart';

export 'package:anitrack/core/providers/user_preferences_provider.dart'
    show FontPresetItem, kAppFontPresets;

const List<FontPresetItem> appFontPresets = kAppFontPresets;

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  final Ref _ref;

  ThemeModeNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).resolvedThemeMode) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      final resolved = next.resolvedThemeMode;
      if (state != resolved) {
        state = resolved;
      }
    });
  }

  void setThemeMode(ThemeMode mode) {
    state = mode;
    _ref.read(userPreferencesProvider.notifier).setThemeMode(mode);
  }
}

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier(ref);
});

class ThemePresetNotifier extends StateNotifier<ThemePreset> {
  final Ref _ref;

  ThemePresetNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).resolvedThemePreset) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      final resolved = next.resolvedThemePreset;
      if (state.id != resolved.id) {
        state = resolved;
      }
    });
  }

  void setPreset(ThemePreset preset) {
    state = preset;
    _ref.read(userPreferencesProvider.notifier).setThemePreset(preset);
  }
}

final themePresetProvider = StateNotifierProvider<ThemePresetNotifier, ThemePreset>((ref) {
  return ThemePresetNotifier(ref);
});

class OledModeNotifier extends StateNotifier<bool> {
  final Ref _ref;

  OledModeNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).oledMode) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      if (state != next.oledMode) {
        state = next.oledMode;
      }
    });
  }

  void setOledMode(bool isOled) {
    state = isOled;
    _ref.read(userPreferencesProvider.notifier).setOledMode(isOled);
  }
}

final oledModeProvider = StateNotifierProvider<OledModeNotifier, bool>((ref) {
  return OledModeNotifier(ref);
});

class FontPresetNotifier extends StateNotifier<FontPresetItem> {
  final Ref _ref;

  FontPresetNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).resolvedFontPreset) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      final resolved = next.resolvedFontPreset;
      if (state.id != resolved.id) {
        state = resolved;
      }
    });
  }

  void setFontPreset(FontPresetItem item) {
    state = item;
    _ref.read(userPreferencesProvider.notifier).setFontPreset(item);
  }
}

final fontPresetProvider = StateNotifierProvider<FontPresetNotifier, FontPresetItem>((ref) {
  return FontPresetNotifier(ref);
});
