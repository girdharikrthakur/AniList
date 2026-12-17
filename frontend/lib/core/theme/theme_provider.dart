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

class GlassmorphismNotifier extends StateNotifier<bool> {
  final Ref _ref;

  GlassmorphismNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).glassmorphismEnabled) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      if (state != next.glassmorphismEnabled) {
        state = next.glassmorphismEnabled;
      }
    });
  }

  void setEnabled(bool enabled) {
    state = enabled;
    _ref.read(userPreferencesProvider.notifier).setGlassmorphismEnabled(enabled);
  }
}

final glassmorphismProvider =
    StateNotifierProvider<GlassmorphismNotifier, bool>((ref) {
  return GlassmorphismNotifier(ref);
});

class GlassTransparencyNotifier extends StateNotifier<double> {
  final Ref _ref;

  GlassTransparencyNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).glassTransparency) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      if ((state - next.glassTransparency).abs() > 0.001) {
        state = next.glassTransparency;
      }
    });
  }

  void setTransparency(double transparency) {
    final safe = transparency
        .clamp(
          UserPreferences.minGlassTransparency,
          UserPreferences.maxGlassTransparency,
        )
        .toDouble();
    state = safe;
    _ref.read(userPreferencesProvider.notifier).setGlassTransparency(safe);
  }
}

final glassTransparencyProvider =
    StateNotifierProvider<GlassTransparencyNotifier, double>((ref) {
  return GlassTransparencyNotifier(ref);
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

class FontScaleNotifier extends StateNotifier<double> {
  final Ref _ref;

  FontScaleNotifier(this._ref)
      : super(_ref.read(userPreferencesProvider).fontScale) {
    _ref.listen<UserPreferences>(userPreferencesProvider, (_, next) {
      if ((state - next.fontScale).abs() > 0.001) {
        state = next.fontScale;
      }
    });
  }

  void setFontScale(double scale) {
    final clamped = scale.clamp(
      UserPreferences.minFontScale,
      UserPreferences.maxFontScale,
    );
    state = clamped;
    _ref.read(userPreferencesProvider.notifier).setFontScale(clamped);
  }
}

final fontScaleProvider = StateNotifierProvider<FontScaleNotifier, double>((ref) {
  return FontScaleNotifier(ref);
});

final customAccentColorProvider = Provider<Color?>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.activeCustomAccentColor));
});

final customSecondaryColorProvider = Provider<Color?>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.activeCustomSecondaryColor));
});

final customBackgroundColorProvider = Provider<Color?>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.activeCustomBackgroundColor));
});

final customForegroundColorProvider = Provider<Color?>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.activeCustomForegroundColor));
});

final customTextColorProvider = Provider<Color?>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.activeCustomTextColor));
});

final customBorderColorProvider = Provider<Color?>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.activeCustomBorderColor));
});

final customShadowColorProvider = Provider<Color?>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.activeCustomShadowColor));
});

final shadowModeProvider = Provider<String>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.shadowMode));
});

final fontWeightStepProvider = Provider<int>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.fontWeightStep));
});

final highContrastModeProvider = Provider<bool>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.highContrastMode));
});

final densityModeProvider = Provider<String>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.densityMode));
});

final gridCardSizeProvider = Provider<String>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.gridCardSize));
});

final listCardSizeProvider = Provider<String>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.listCardSize));
});

final cornerStyleProvider = Provider<String>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.cornerStyle));
});

final contentWidthModeProvider = Provider<String>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.contentWidthMode));
});

final tabularNumeralsProvider = Provider<bool>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.tabularNumerals));
});

final reducedMotionProvider = Provider<bool>((ref) {
  return ref.watch(userPreferencesProvider.select((p) => p.reducedMotion));
});
