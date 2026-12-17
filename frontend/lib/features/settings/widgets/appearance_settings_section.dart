import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/l10n/app_locale_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/features/settings/widgets/workspace_theme_studio_sheet.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class AppearanceSettingsSection extends ConsumerStatefulWidget {
  const AppearanceSettingsSection({super.key});

  @override
  ConsumerState<AppearanceSettingsSection> createState() =>
      _AppearanceSettingsSectionState();
}

class _AppearanceSettingsSectionState
    extends ConsumerState<AppearanceSettingsSection> {
  final ValueNotifier<double?> _previewFontScale = ValueNotifier<double?>(null);

  @override
  void dispose() {
    _previewFontScale.dispose();
    super.dispose();
  }

  Widget _buildCard(BuildContext context, {required List<Widget> children}) {
    return GlassContainer(
      padding: EdgeInsets.zero,
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildPresetGroup({
    required BuildContext context,
    required WidgetRef ref,
    required String label,
    required IconData icon,
    required List<ThemePreset> presets,
    required ThemePreset currentPreset,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: cs.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 420 ? 3 : 2;
            final rows = <Widget>[];
            for (var start = 0; start < presets.length; start += columns) {
              if (start > 0) rows.add(const SizedBox(height: 6));
              final slice = presets.skip(start).take(columns).toList();
              rows.add(
                Row(
                  children: [
                    for (var i = 0; i < columns; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: i < slice.length
                            ? _buildPresetTile(
                                context: context,
                                ref: ref,
                                preset: slice[i],
                                isSelected: currentPreset.id == slice[i].id,
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: rows,
            );
          },
        ),
      ],
    );
  }

  Widget _buildPresetTile({
    required BuildContext context,
    required WidgetRef ref,
    required ThemePreset preset,
    required bool isSelected,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDarkCard = preset.preferredMode == ThemeMode.dark;
    // Keep foreground contrast high: brighter ink + lighter lifted foreground in Dark Mode;
    // deeper ink + darker tinted foreground in Light Mode.
    final fgOnCard = isDarkCard ? const Color(0xFFF8FAFC) : const Color(0xFF090F1D);
    final tileFill = preset.surfaceColor;
    final borderColor = isSelected
        ? (preset.isMonochrome ? cs.onSurface : preset.primary)
        : (isDarkCard
            ? Colors.white.withValues(alpha: 0.22)
            : Colors.black.withValues(alpha: 0.18));

    final tileRadius = AniSurfaceStyle.panelBorderRadiusOf(context);
    return Tooltip(
      message: preset.name,
      child: InkWell(
        borderRadius: tileRadius,
        onTap: () => ref.read(themePresetProvider.notifier).setPreset(preset),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: tileFill,
            borderRadius: tileRadius,
            border: Border.all(
              color: borderColor,
              width: isSelected ? 1.8 : 1.0,
            ),
            boxShadow: isSelected
                ? AppShadows.customGlow(
                    context,
                    color: preset.primary,
                    alpha: 0.28,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                : null,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                decoration: BoxDecoration(
                  color: preset.canvasColor,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDarkCard
                        ? Colors.white.withValues(alpha: 0.16)
                        : Colors.black.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: preset.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: preset.secondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  preset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: fgOnCard,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                isSelected ? Symbols.check_circle : preset.icon,
                size: 14,
                color: isSelected
                    ? (preset.isMonochrome ? fgOnCard : preset.primary)
                    : fgOnCard.withValues(alpha: 0.78),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
            borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.3),
            ),
          ),
          child: Icon(icon, size: 17, color: cs.onSurfaceVariant),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing,
        ],
      ],
    );
  }

  Widget _buildThemeModeSegment({
    required BuildContext context,
    required WidgetRef ref,
    required ThemeMode mode,
    required ThemeMode currentMode,
    required IconData icon,
    required String label,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = mode == currentMode;

    return Expanded(
      child: Material(
        color: isSelected
            ? cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.85 : 0.95)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            AniSurfaceStyle.buttonRadiusOf(context, compact: true),
          ),
          side: BorderSide(
            color: isSelected
                ? cs.outlineVariant.withValues(alpha: isDark ? 0.7 : 0.85)
                : Colors.transparent,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => ref.read(themeModeProvider.notifier).setThemeMode(mode),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: isSelected ? cs.onSurface : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected ? cs.onSurface : cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentThemeMode = ref.watch(themeModeProvider);
    final currentThemePreset = ref.watch(themePresetProvider);
    final isOled = ref.watch(oledModeProvider);
    final currentFont = ref.watch(fontPresetProvider);
    final committedFontScale = ref.watch(fontScaleProvider);
    final appLocaleCode = ref.watch(userPreferencesProvider.select((p) => p.appLocale));
    final titleLanguage = ref.watch(userPreferencesProvider.select((p) => p.titleLanguage));
    final systemLocale = View.of(context).platformDispatcher.locale;
    final effectiveLocaleOption = resolveEffectiveLocaleOption(appLocaleCode, systemLocale);
    final prefs = ref.watch(userPreferencesProvider);
    final prefsNotifier = ref.read(userPreferencesProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Theme Mode Card (inline segmented switcher)
        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCardHeader(
                    context,
                    icon: currentThemeMode == ThemeMode.light
                        ? Symbols.light_mode
                        : currentThemeMode == ThemeMode.dark
                            ? Symbols.dark_mode
                            : Symbols.brightness_auto,
                    title: l10n.appearanceThemeMode,
                    subtitle: switch (currentThemeMode) {
                      ThemeMode.dark => l10n.appearanceThemeModeDarkDesc,
                      ThemeMode.light => l10n.appearanceThemeModeLightDesc,
                      ThemeMode.system => l10n.appearanceThemeModeSystemDesc,
                    },
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLowest.withValues(alpha: 0.45),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        _buildThemeModeSegment(
                          context: context,
                          ref: ref,
                          mode: ThemeMode.dark,
                          currentMode: currentThemeMode,
                          icon: Symbols.dark_mode,
                          label: l10n.appearanceDarkMode,
                        ),
                        const SizedBox(width: 4),
                        _buildThemeModeSegment(
                          context: context,
                          ref: ref,
                          mode: ThemeMode.light,
                          currentMode: currentThemeMode,
                          icon: Symbols.light_mode,
                          label: l10n.appearanceLightMode,
                        ),
                        const SizedBox(width: 4),
                        _buildThemeModeSegment(
                          context: context,
                          ref: ref,
                          mode: ThemeMode.system,
                          currentMode: currentThemeMode,
                          icon: Symbols.brightness_auto,
                          label: l10n.appearanceSystemDefault,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // 2. Color Palettes & Presets Card
        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCardHeader(
                    context,
                    icon: Symbols.palette,
                    title: l10n.appearanceAccentPreset,
                    subtitle: 'Choose curated dark or light palettes and surface depth',
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.15),
                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      ),
                      child: Text(
                        prefs.hasAnyCustomColor
                            ? '${currentThemePreset.name} · Custom'
                            : currentThemePreset.name,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildPresetGroup(
                    context: context,
                    ref: ref,
                    label: l10n.appearanceDarkMode,
                    icon: Symbols.dark_mode,
                    presets: AppColors.darkThemePresets,
                    currentPreset: currentThemePreset,
                  ),
                  const SizedBox(height: 12),
                  _buildPresetGroup(
                    context: context,
                    ref: ref,
                    label: l10n.appearanceLightMode,
                    icon: Symbols.light_mode,
                    presets: AppColors.lightThemePresets,
                    currentPreset: currentThemePreset,
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            const Padding(
              padding: EdgeInsets.all(16),
              child: StudioCustomColorsSection(),
            ),
            const Divider(height: 1, thickness: 0.5),
            const Padding(
              padding: EdgeInsets.all(16),
              child: StudioShadowDepthSection(),
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.contrast),
              title: Text(l10n.appearanceOledTitle),
              subtitle: Text(l10n.appearanceOledSub),
              value: isOled,
              onChanged: (val) => ref.read(oledModeProvider.notifier).setOledMode(val),
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.high_quality),
              title: const Text('High Contrast Mode'),
              subtitle: const Text(
                'Boosts borders, outlines, and text legibility across cards',
              ),
              value: prefs.highContrastMode,
              onChanged: prefsNotifier.setHighContrastMode,
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.motion_photos_off),
              title: const Text('Reduced Motion & Instant Mode'),
              subtitle: const Text(
                'Minimize route transition slides, hover scaling, and UI motion',
              ),
              value: prefs.reducedMotion,
              onChanged: prefsNotifier.setReducedMotion,
            ),
          ],
        ),

        const SizedBox(height: 14),

        // 3. Workspace Layout & Startup Card
        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: _buildCardHeader(
                context,
                icon: Symbols.tune,
                title: 'Workspace Layout & Startup',
                subtitle: 'Adjust information density, corner radius, canvas width, and start tab',
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: StudioWorkspaceLayoutSection(),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // 3. Typography & Language Card
        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: _buildCardHeader(
                context,
                icon: Symbols.font_download,
                title: l10n.appearanceTypographyTitle,
                subtitle: 'Configure typography, interface language, and anime title format',
              ),
            ),
            _AppearanceDropdownRow<FontPresetItem>(
              title: l10n.appearanceTypographyTitle,
              subtitle: currentFont.subtitle,
              value: currentFont,
              menuHeader: l10n.appearanceTypographyDialogTitle,
              items: appFontPresets
                  .map(
                    (font) => AniDropdownItem<FontPresetItem>(
                      value: font,
                      label: font.name,
                      sublabel: font.subtitle,
                      icon: Symbols.format_size,
                    ),
                  )
                  .toList(),
              onChanged: (selected) {
                ref.read(fontPresetProvider.notifier).setFontPreset(selected);
              },
            ),
            const Divider(height: 1, thickness: 0.5),
            _buildFontScaleRow(
              context: context,
              committedScale: committedFontScale,
            ),
            const Divider(height: 1, thickness: 0.5),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: StudioFontWeightSection(),
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.pin),
              title: const Text('Tabular Numerals'),
              subtitle: const Text(
                'Equal-width figures for aligned scores, episode counts, and counters',
              ),
              value: prefs.tabularNumerals,
              onChanged: prefsNotifier.setTabularNumerals,
            ),
            const Divider(height: 1, thickness: 0.5),
            _AppearanceDropdownRow<String>(
              title: l10n.appearanceAppLanguageTitle,
              subtitle: appLocaleCode == kSystemAppLocaleCode
                  ? '${l10n.appearanceAppLanguageSystem} · ${effectiveLocaleOption.nativeName}'
                  : effectiveLocaleOption.englishName,
              value: appLocaleCode,
              menuHeader: l10n.appearanceAppLanguageDialogTitle,
              searchable: true,
              items: [
                AniDropdownItem<String>(
                  value: kSystemAppLocaleCode,
                  label: l10n.appearanceAppLanguageSystem,
                  sublabel: l10n.appearanceAppLanguageSystemSub(
                    resolveEffectiveLocaleOption(kSystemAppLocaleCode, systemLocale).nativeName,
                  ),
                  icon: Symbols.settings_suggest,
                ),
                ...kAppLocaleOptions.map(
                  (opt) => AniDropdownItem<String>(
                    value: opt.code,
                    label: opt.nativeName,
                    sublabel: opt.englishName,
                    icon: Symbols.translate,
                  ),
                ),
              ],
              onChanged: (selected) {
                if (selected == appLocaleCode) return;
                ref.read(appLocaleProvider.notifier).setLocaleCode(selected);
                final targetOpt = resolveEffectiveLocaleOption(selected, systemLocale);
                final targetL10n = lookupAppLocalizations(targetOpt.locale);
                final displayName = selected == kSystemAppLocaleCode
                    ? '${targetL10n.appearanceAppLanguageSystem} (${targetOpt.nativeName})'
                    : targetOpt.nativeName;
                InAppNotification.success(
                  context,
                  targetL10n.appearanceLanguageApplied(displayName),
                );
              },
            ),
            const Divider(height: 1, thickness: 0.5),
            _AppearanceDropdownRow<String>(
              title: l10n.appearanceTitleLanguageTitle,
              subtitle: titleLanguage == 'Romaji'
                  ? l10n.appearanceTitleLanguageRomajiDesc
                  : titleLanguage == 'English'
                      ? l10n.appearanceTitleLanguageEnglishDesc
                      : l10n.appearanceTitleLanguageNativeDesc,
              value: titleLanguage,
              menuHeader: l10n.appearanceTitleLanguageDialogTitle,
              items: [
                AniDropdownItem<String>(
                  value: 'Romaji',
                  label: l10n.appearanceTitleLanguageRomaji,
                  sublabel: l10n.appearanceTitleLanguageRomajiDesc,
                  icon: Symbols.language,
                ),
                AniDropdownItem<String>(
                  value: 'English',
                  label: l10n.appearanceTitleLanguageEnglish,
                  sublabel: l10n.appearanceTitleLanguageEnglishDesc,
                  icon: Symbols.translate,
                ),
                AniDropdownItem<String>(
                  value: 'Native Japanese',
                  label: l10n.appearanceTitleLanguageNative,
                  sublabel: l10n.appearanceTitleLanguageNativeDesc,
                  icon: Symbols.edit_note,
                ),
              ],
              onChanged: (selected) {
                ref.read(userPreferencesProvider.notifier).setTitleLanguage(selected);
              },
            ),
          ],
        ),

        const SizedBox(height: 14),

        // Live Theme Preview Card
        ValueListenableBuilder<double?>(
          valueListenable: _previewFontScale,
          builder: (context, draggingScale, previewChild) {
            final effectiveScale = draggingScale ?? committedFontScale;
            final currentMedia = MediaQuery.of(context);
            final currentLinear = currentMedia.textScaler.scale(1.0);
            final safeCommitted = committedFontScale > 0 ? committedFontScale : 1.0;
            final previewTextScale =
                ((currentLinear / safeCommitted) * effectiveScale).clamp(0.75, 1.8);

            return MediaQuery(
              data: currentMedia.copyWith(
                textScaler: TextScaler.linear(previewTextScale),
              ),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: AppSurfaces.cardDecoration(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Symbols.visibility, size: 16, color: colorScheme.primary),
                            const SizedBox(width: 6),
                            Text(
                              l10n.appearanceLivePreviewTitle,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: colorScheme.primary.withValues(alpha: 0.15),
                              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            ),
                            child: Text(
                              '${currentThemePreset.name} · ${currentFont.name} · ${(effectiveScale * 100).round()}%',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    previewChild!,
                  ],
                ),
              ),
            );
          },
          child: Row(
            children: [
              Container(
                width: 48,
                height: 64,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.2),
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                  border: Border.all(color: colorScheme.primary.withValues(alpha: 0.4)),
                ),
                child: Icon(Symbols.movie, size: 26, color: colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleLanguage == 'Native Japanese'
                          ? '葬送のフリーレン'
                          : titleLanguage == 'English'
                              ? 'Frieren: Beyond Journey\'s End'
                              : 'Sousou no Frieren',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      l10n.appearanceLivePreviewSampleMeta(
                        '${AnimeL10nMapper.genre(l10n, 'Adventure')}, ${AnimeL10nMapper.genre(l10n, 'Drama')}, ${AnimeL10nMapper.genre(l10n, 'Fantasy')}',
                        l10n.episodeCount(28),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                          ),
                          child: Text(
                            '9.3',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AniButton.tonal(
                          size: AniButtonSize.small,
                          label: AnimeL10nMapper.watchlistStatus(l10n, 'watching'),
                          onPressed: () => context.push(AppRoutes.watchlist),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // 6. Studio Presets & Shareable Config JSON Card
        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: _buildCardHeader(
                context,
                icon: Symbols.layers,
                title: 'Studio Presets & Backup',
                subtitle: 'Apply 1-click studio recipes or import/export shareable theme JSON',
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: StudioRecipesAndJsonSection(showResetButton: true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFontScaleRow({
    required BuildContext context,
    required double committedScale,
  }) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: ValueListenableBuilder<double?>(
        valueListenable: _previewFontScale,
        builder: (context, draggingScale, _) {
          final displayScale = (draggingScale ?? committedScale).clamp(
            UserPreferences.minFontScale,
            UserPreferences.maxFontScale,
          );
          final pct = (displayScale * 100).round();
          final isDefault = (displayScale - 1.0).abs() < 0.01;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.appearanceFontSizeTitle,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.appearanceFontSizeSub,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (!isDefault) ...[
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        _previewFontScale.value = null;
                        ref.read(fontScaleProvider.notifier).setFontScale(1.0);
                      },
                      child: Text(
                        l10n.appearanceFontSizeReset,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.14),
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    ),
                    child: Text(
                      '$pct%',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    'A',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        tickMarkShape: SliderTickMarkShape.noTickMark,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                      ),
                      child: Slider(
                        key: const Key('appearance_font_scale_slider'),
                        value: displayScale,
                        min: UserPreferences.minFontScale,
                        max: UserPreferences.maxFontScale,
                        onChanged: (val) {
                          _previewFontScale.value = val;
                        },
                        onChangeEnd: (val) {
                          _previewFontScale.value = null;
                          ref.read(fontScaleProvider.notifier).setFontScale(val);
                        },
                      ),
                    ),
                  ),
                  Text(
                    'A',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AppearanceDropdownRow<T> extends StatefulWidget {
  final String title;
  final String subtitle;
  final T value;
  final List<AniDropdownItem<T>> items;
  final ValueChanged<T> onChanged;
  final String? menuHeader;
  final bool? searchable;

  const _AppearanceDropdownRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.items,
    required this.onChanged,
    this.menuHeader,
    this.searchable,
  });

  @override
  State<_AppearanceDropdownRow<T>> createState() =>
      _AppearanceDropdownRowState<T>();
}

class _AppearanceDropdownRowState<T> extends State<_AppearanceDropdownRow<T>> {
  final AniDropdownController _controller = AniDropdownController();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        widget.subtitle,
        style: TextStyle(fontSize: 11.5, color: colorScheme.onSurfaceVariant),
      ),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 175),
        child: AniDropdown<T>(
          controller: _controller,
          value: widget.value,
          items: widget.items,
          menuHeader: widget.menuHeader,
          searchable: widget.searchable,
          menuAlign: Alignment.centerRight,
          menuMinWidth: 250,
          height: AppDimensions.controlMd,
          onChanged: widget.onChanged,
        ),
      ),
      onTap: _controller.toggle,
    );
  }
}
