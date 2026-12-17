import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

enum _StudioTab {
  appearance,
  layout,
  typeAndFx,
  presets,
}

class _StudioRecipe {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Map<String, dynamic> patch;

  const _StudioRecipe({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.patch,
  });
}

const List<_StudioRecipe> _studioRecipes = [
  _StudioRecipe(
    id: 'editorial',
    title: 'Editorial Balanced',
    subtitle: 'Comfortable density, 1400px canvas, standard corners, frosted glass',
    icon: Symbols.dashboard,
    patch: {
      'theme_mode': 'dark',
      'theme_preset_id': 'amber',
      'custom_accent_hex': null,
      'custom_secondary_hex': null,
      'custom_background_hex': null,
      'custom_foreground_hex': null,
      'custom_text_hex': null,
      'custom_border_hex': null,
      'custom_shadow_hex': null,
      'oled_mode': false,
      'high_contrast_mode': false,
      'density_mode': 'comfortable',
      'corner_style': 'standard',
      'shadow_mode': 'standard',
      'content_width_mode': 'contained',
      'glassmorphism_enabled': true,
      'glass_transparency': 0.48,
      'font_family_id': 'google_sans',
      'font_scale': 1.0,
      'font_weight_step': 0,
      'tabular_numerals': false,
      'reduced_motion': false,
    },
  ),
  _StudioRecipe(
    id: 'power_grid',
    title: 'Dense Catalog Grid',
    subtitle: 'Compact density, sharp 4px corners, full-bleed width, tabular numbers',
    icon: Symbols.view_compact,
    patch: {
      'theme_mode': 'dark',
      'theme_preset_id': 'cyan',
      'custom_accent_hex': null,
      'custom_secondary_hex': null,
      'custom_background_hex': null,
      'custom_foreground_hex': null,
      'custom_text_hex': null,
      'custom_border_hex': null,
      'custom_shadow_hex': null,
      'oled_mode': true,
      'high_contrast_mode': true,
      'density_mode': 'compact',
      'corner_style': 'sharp',
      'shadow_mode': 'subtle',
      'content_width_mode': 'full',
      'glassmorphism_enabled': true,
      'glass_transparency': 0.35,
      'font_family_id': 'jetbrains_mono',
      'font_scale': 0.95,
      'font_weight_step': 0,
      'tabular_numerals': true,
      'reduced_motion': true,
    },
  ),
  _StudioRecipe(
    id: 'cinema_lounge',
    title: 'Cinema Lounge',
    subtitle: 'Spacious ergonomics, fluid pill geometry, OLED dark violet glass',
    icon: Symbols.weekend,
    patch: {
      'theme_mode': 'dark',
      'theme_preset_id': 'violet',
      'custom_accent_hex': null,
      'custom_secondary_hex': null,
      'custom_background_hex': null,
      'custom_foreground_hex': null,
      'custom_text_hex': null,
      'custom_border_hex': null,
      'custom_shadow_hex': null,
      'oled_mode': true,
      'high_contrast_mode': false,
      'density_mode': 'spacious',
      'corner_style': 'pill',
      'shadow_mode': 'elevated',
      'content_width_mode': 'contained',
      'glassmorphism_enabled': true,
      'glass_transparency': 0.62,
      'font_family_id': 'outfit',
      'font_scale': 1.04,
      'font_weight_step': 0,
      'tabular_numerals': false,
      'reduced_motion': false,
    },
  ),
  _StudioRecipe(
    id: 'daylight_crisp',
    title: 'High-Contrast Daylight',
    subtitle: 'Light canvas, crisp outline contrast, Inter readability & tabular metrics',
    icon: Symbols.light_mode,
    patch: {
      'theme_mode': 'light',
      'theme_preset_id': 'sakura',
      'custom_accent_hex': null,
      'custom_secondary_hex': null,
      'custom_background_hex': null,
      'custom_foreground_hex': null,
      'custom_text_hex': null,
      'custom_border_hex': null,
      'custom_shadow_hex': null,
      'oled_mode': false,
      'high_contrast_mode': true,
      'density_mode': 'comfortable',
      'corner_style': 'standard',
      'shadow_mode': 'subtle',
      'content_width_mode': 'contained',
      'glassmorphism_enabled': false,
      'glass_transparency': 0.40,
      'font_family_id': 'inter',
      'font_scale': 1.02,
      'font_weight_step': 1,
      'tabular_numerals': true,
      'reduced_motion': false,
    },
  ),
];

/// Launches the unified Workspace & Theme Studio as a responsive dialog on
/// tablet/desktop or a tall bottom sheet on mobile.
Future<void> showWorkspaceThemeStudio(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= AppBreakpoints.mobile) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 660,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
          ),
          child: const WorkspaceThemeStudioPanel(isDialog: true),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.90,
      child: const WorkspaceThemeStudioPanel(isDialog: false),
    ),
  );
}

class WorkspaceThemeStudioPanel extends ConsumerStatefulWidget {
  final bool isDialog;

  const WorkspaceThemeStudioPanel({
    super.key,
    required this.isDialog,
  });

  @override
  ConsumerState<WorkspaceThemeStudioPanel> createState() =>
      _WorkspaceThemeStudioPanelState();
}

class _WorkspaceThemeStudioPanelState
    extends ConsumerState<WorkspaceThemeStudioPanel> {
  _StudioTab _activeTab = _StudioTab.appearance;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(userPreferencesProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sheetRadius = widget.isDialog
        ? AniSurfaceStyle.dialogBorderRadiusOf(context)
        : AniSurfaceStyle.sheetBorderRadiusOf(context);

    return GlassContainer(
      blur: AppSurfaces.overlayBlurSigma,
      tier: GlassSurfaceTier.overlay,
      borderRadius: sheetRadius,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (!widget.isDialog)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(
                      AniSurfaceStyle.inputRadiusOf(context),
                    ),
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.30),
                    ),
                  ),
                  child: Icon(Symbols.palette, size: 20, color: cs.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Workspace & Theme Studio',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Personalize visual accents, information density, and layout controls',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close Studio',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Symbols.close,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          // Live Interactive Preview
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: _StudioLivePreviewCard(prefs: prefs),
          ),

          // 4-Tab Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
            ),
            child: Row(
              children: [
                _buildTabItem(
                  tab: _StudioTab.appearance,
                  icon: Symbols.light_mode,
                  label: 'Appearance',
                ),
                _buildTabItem(
                  tab: _StudioTab.layout,
                  icon: Symbols.tune,
                  label: 'Layout',
                ),
                _buildTabItem(
                  tab: _StudioTab.typeAndFx,
                  icon: Symbols.text_fields,
                  label: 'Type & FX',
                ),
                _buildTabItem(
                  tab: _StudioTab.presets,
                  icon: Symbols.layers,
                  label: 'Presets',
                ),
              ],
            ),
          ),

          // Tab Content Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: switch (_activeTab) {
                _StudioTab.appearance => _buildAppearanceTab(context, prefs),
                _StudioTab.layout => _buildLayoutTab(context, prefs),
                _StudioTab.typeAndFx => _buildTypeAndFxTab(context, prefs),
                _StudioTab.presets => _buildPresetsTab(context, prefs),
              },
            ),
          ),

          // Sticky Footer
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow.withValues(alpha: 0.55),
              border: Border(
                top: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
            ),
            child: Row(
              children: [
                AniButton.ghost(
                  onPressed: () {
                    ref
                        .read(userPreferencesProvider.notifier)
                        .resetWorkspaceStudioDefaults();
                    InAppNotification.info(
                      context,
                      'Workspace & Theme Studio reset to defaults',
                    );
                  },
                  icon: Symbols.restart_alt,
                  label: 'Reset to Defaults',
                  size: AniButtonSize.small,
                ),
                const Spacer(),
                AniButton.primary(
                  onPressed: () => Navigator.of(context).pop(),
                  label: 'Done',
                  size: AniButtonSize.medium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabItem({
    required _StudioTab tab,
    required IconData icon,
    required String label,
  }) {
    final cs = Theme.of(context).colorScheme;
    final selected = _activeTab == tab;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _activeTab = tab),
        borderRadius: AniSurfaceStyle.navBorderRadiusOf(context),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? cs.primary : Colors.transparent,
                width: 2.2,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? cs.primary : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? cs.primary : cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String text) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _buildAppearanceTab(BuildContext context, UserPreferences prefs) {
    final cs = Theme.of(context).colorScheme;
    final notifier = ref.read(userPreferencesProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionTitle('Theme Mode'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StudioOptionCard(
                title: 'Dark',
                subtitle: 'Low-glare studio',
                icon: Symbols.dark_mode,
                selected: prefs.themeMode == 'dark',
                onTap: () => notifier.setThemeMode(ThemeMode.dark),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                title: 'Light',
                subtitle: 'Daylight contrast',
                icon: Symbols.light_mode,
                selected: prefs.themeMode == 'light',
                onTap: () => notifier.setThemeMode(ThemeMode.light),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                title: 'System',
                subtitle: 'Follow OS theme',
                icon: Symbols.brightness_auto,
                selected: prefs.themeMode == 'system',
                onTap: () => notifier.setThemeMode(ThemeMode.system),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),
        _buildSectionTitle('Accent Presets'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: AppColors.themePresets.map((preset) {
            final isSelected = prefs.themePresetId == preset.id &&
                !prefs.hasAnyCustomColor;
            return InkWell(
              onTap: () => notifier.setThemePreset(preset),
              borderRadius: BorderRadius.circular(
                AniSurfaceStyle.inputRadiusOf(context),
              ),
              child: AnimatedContainer(
                duration: AniSurfaceStyle.isReducedMotion(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? cs.primary.withValues(alpha: 0.14)
                      : cs.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(
                    AniSurfaceStyle.inputRadiusOf(context),
                  ),
                  border: Border.all(
                    color: isSelected
                        ? cs.primary
                        : cs.outlineVariant.withValues(alpha: 0.45),
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: preset.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      preset.name,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? cs.primary : cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 16),
        const StudioCustomColorsSection(),

        const SizedBox(height: 16),
        const StudioShadowDepthSection(),

        const SizedBox(height: 16),
        _StudioSwitchRow(
          icon: Symbols.contrast,
          title: 'OLED Pure Black Canvas',
          subtitle: 'True #000000 background surface in dark mode',
          value: prefs.oledMode,
          onChanged: notifier.setOledMode,
        ),
        const SizedBox(height: 8),
        _StudioSwitchRow(
          icon: Symbols.high_quality,
          title: 'High Contrast Mode',
          subtitle: 'Boosts borders, outlines, and text legibility across cards',
          value: prefs.highContrastMode,
          onChanged: notifier.setHighContrastMode,
        ),
      ],
    );
  }

  Widget _buildLayoutTab(BuildContext context, UserPreferences prefs) {
    return const StudioWorkspaceLayoutSection();
  }

  Widget _buildTypeAndFxTab(BuildContext context, UserPreferences prefs) {
    final cs = Theme.of(context).colorScheme;
    final notifier = ref.read(userPreferencesProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionTitle('Interface Font Family (${kAppFontPresets.length} Fonts)'),
        const SizedBox(height: 8),
        Column(
          children: kAppFontPresets.map((font) {
            final isSelected = prefs.fontFamilyId == font.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: () => notifier.setFontPreset(font),
                borderRadius: BorderRadius.circular(
                  AniSurfaceStyle.inputRadiusOf(context),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? cs.primary.withValues(alpha: 0.14)
                        : cs.surfaceContainerHighest.withValues(alpha: 0.30),
                    borderRadius: BorderRadius.circular(
                      AniSurfaceStyle.inputRadiusOf(context),
                    ),
                    border: Border.all(
                      color: isSelected
                          ? cs.primary
                          : cs.outlineVariant.withValues(alpha: 0.40),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              font.name,
                              style: AppTheme.previewStyleForFont(
                                font.id,
                                TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: isSelected ? cs.primary : cs.onSurface,
                                ),
                              ),
                            ),
                            Text(
                              font.subtitle,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (isSelected)
                        Icon(Symbols.check_circle, size: 18, color: cs.primary),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 12),
        const StudioFontWeightSection(),

        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildSectionTitle('Font Scale')),
            Text(
              '${(prefs.fontScale * 100).round()}%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: cs.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Slider(
          value: prefs.fontScale,
          min: UserPreferences.minFontScale,
          max: UserPreferences.maxFontScale,
          divisions: 10,
          onChanged: notifier.setFontScale,
        ),

        const SizedBox(height: 6),
        _StudioSwitchRow(
          icon: Symbols.pin,
          title: 'Tabular Numerals',
          subtitle: 'Equal-width figures for aligned scores, episode counts, and counters',
          value: prefs.tabularNumerals,
          onChanged: notifier.setTabularNumerals,
        ),

        const SizedBox(height: 10),
        const StudioShadowDepthSection(),

        const SizedBox(height: 6),
        _StudioSwitchRow(
          icon: Symbols.motion_photos_off,
          title: 'Reduced Motion & Instant Mode',
          subtitle: 'Minimize route transition slides, hover scaling, and UI motion',
          value: prefs.reducedMotion,
          onChanged: notifier.setReducedMotion,
        ),
      ],
    );
  }

  Widget _buildPresetsTab(BuildContext context, UserPreferences prefs) {
    return const StudioRecipesAndJsonSection(showResetButton: false);
  }
}

class _StudioLivePreviewCard extends StatelessWidget {
  final UserPreferences prefs;

  const _StudioLivePreviewCard({required this.prefs});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accentLabel = prefs.hasAnyCustomColor
        ? 'custom'
        : prefs.resolvedThemePreset.id;
    final tagLabel = '${prefs.themeMode}  •  ${prefs.densityMode}  •  $accentLabel';
    final figureStyle = prefs.tabularNumerals
        ? const [FontFeature.tabularFigures()]
        : null;
    final densityPad = 12 * AniSurfaceStyle.densityScaleOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'LIVE INTERACTIVE PREVIEW',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: cs.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(
                  AniSurfaceStyle.chipRadiusOf(context),
                ),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                tagLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                  fontFeatures: figureStyle,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: EdgeInsets.all(densityPad),
          decoration: AppSurfaces.panelDecoration(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AniButton.primary(
                    onPressed: () {},
                    label: 'Action Button',
                    size: AniButtonSize.small,
                  ),
                  const SizedBox(width: 8),
                  AniFilterChip(
                    label: 'Active Status',
                    isSelected: true,
                    onTap: () {},
                  ),
                  const Spacer(),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Tracked Episodes',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '14,892',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontFeatures: figureStyle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '+8.4%',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.watching,
                              fontFeatures: figureStyle,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              SizedBox(height: densityPad * 0.7),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '#104 • Re:Zero - Season 3 Episode ...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                        fontFeatures: figureStyle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '99.8% Synced',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontFeatures: figureStyle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StudioOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _StudioOptionCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = AniSurfaceStyle.inputRadiusOf(context);
    final sp = context.aniSpacing;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: AnimatedContainer(
        duration: AniSurfaceStyle.isReducedMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 140),
        padding: EdgeInsets.symmetric(
          horizontal: sp.controlPadH - 1.0,
          vertical: sp.cardPad - 2.0,
        ),
        decoration: BoxDecoration(
          color: selected
              ? cs.primary.withValues(alpha: 0.13)
              : cs.surfaceContainerHighest.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: selected
                ? cs.primary
                : cs.outlineVariant.withValues(alpha: 0.45),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 15,
                    color: selected ? cs.primary : cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? cs.primary : cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: sp.xs),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.3,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudioSwitchRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _StudioSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final radius = AniSurfaceStyle.inputRadiusOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.42),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: value ? cs.primary : cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

Widget _studioSectionTitle(BuildContext context, String text) {
  return Text(
    text,
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
  );
}

enum _CustomColorRole {
  accent,
  secondary,
  background,
  foreground,
  text,
  border,
  shadow,
}

/// Custom Theme Builder & Color Picker matching an inline role-tile strip
/// that opens a Chromatic Color Wheel + Brightness/Opacity modal dialog.
class StudioCustomColorsSection extends ConsumerWidget {
  const StudioCustomColorsSection({super.key});

  static const List<Color> _vividSwatches = [
    Color(0xFFF59E0B),
    Color(0xFF06B6D4),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
    Color(0xFFEC4899),
    Color(0xFF3B82F6),
    Color(0xFFF97316),
    Color(0xFFEF4444),
    Color(0xFF14B8A6),
    Color(0xFF6366F1),
  ];

  static const List<Color> _surfaceDarkSwatches = [
    Color(0xFF000000),
    Color(0xFF0A0A0A),
    Color(0xFF090C12),
    Color(0xFF0F172A),
    Color(0xFF141824),
    Color(0xFF1E1E1E),
    Color(0xFF1E2636),
    Color(0xFF23192D),
    Color(0xFF122320),
    Color(0xFF27272A),
  ];

  static const List<Color> _surfaceLightSwatches = [
    Color(0xFFFFFFFF),
    Color(0xFFFAFAFA),
    Color(0xFFF7F9FC),
    Color(0xFFF1F5F9),
    Color(0xFFE8EDF5),
    Color(0xFFFEF2F2),
    Color(0xFFECFDF5),
    Color(0xFFE2E8F0),
    Color(0xFFF3E8FF),
    Color(0xFFFFF7ED),
  ];

  static const List<Color> _textSwatches = [
    Color(0xFFFFFFFF),
    Color(0xFFF8FAFC),
    Color(0xFFE2E8F0),
    Color(0xFFFDE68A),
    Color(0xFF99F6E4),
    Color(0xFFBAE6FD),
    Color(0xFF334155),
    Color(0xFF1E293B),
    Color(0xFF090F1D),
    Color(0xFF000000),
  ];

  String _roleLabel(_CustomColorRole role) => switch (role) {
    _CustomColorRole.background => 'Background',
    _CustomColorRole.foreground => 'Foreground',
    _CustomColorRole.accent => 'Primary Accent',
    _CustomColorRole.secondary => 'Secondary Accent',
    _CustomColorRole.text => 'Primary Text',
    _CustomColorRole.border => 'Border / Outline',
    _CustomColorRole.shadow => 'Shadow Tint',
  };

  Color? _savedFor(_CustomColorRole role, UserPreferences prefs) =>
      switch (role) {
        _CustomColorRole.accent => prefs.resolvedCustomAccentColor,
        _CustomColorRole.secondary => prefs.resolvedCustomSecondaryColor,
        _CustomColorRole.background => prefs.resolvedCustomBackgroundColor,
        _CustomColorRole.foreground => prefs.resolvedCustomForegroundColor,
        _CustomColorRole.text => prefs.resolvedCustomTextColor,
        _CustomColorRole.border => prefs.resolvedCustomBorderColor,
        _CustomColorRole.shadow => prefs.resolvedCustomShadowColor,
      };

  Color _effectiveColorFor(_CustomColorRole role, ColorScheme cs) =>
      switch (role) {
        _CustomColorRole.accent => cs.primary,
        _CustomColorRole.secondary => cs.secondary,
        _CustomColorRole.background => cs.surface,
        _CustomColorRole.foreground => cs.surfaceContainer,
        _CustomColorRole.text => cs.onSurface,
        _CustomColorRole.border => cs.outlineVariant,
        _CustomColorRole.shadow => cs.primary,
      };

  void _setRoleColor(WidgetRef ref, _CustomColorRole role, Color? color) {
    final notifier = ref.read(userPreferencesProvider.notifier);
    switch (role) {
      case _CustomColorRole.accent:
        notifier.setCustomAccentColor(color);
      case _CustomColorRole.secondary:
        notifier.setCustomSecondaryColor(color);
      case _CustomColorRole.background:
        notifier.setCustomBackgroundColor(color);
      case _CustomColorRole.foreground:
        notifier.setCustomForegroundColor(color);
      case _CustomColorRole.text:
        notifier.setCustomTextColor(color);
      case _CustomColorRole.border:
        notifier.setCustomBorderColor(color);
      case _CustomColorRole.shadow:
        notifier.setCustomShadowColor(color);
    }
  }

  List<Color> _swatchesFor(_CustomColorRole role, Brightness brightness) {
    return switch (role) {
      _CustomColorRole.background || _CustomColorRole.foreground =>
        brightness == Brightness.dark
            ? _surfaceDarkSwatches
            : _surfaceLightSwatches,
      _CustomColorRole.text => _textSwatches,
      _ => _vividSwatches,
    };
  }

  Future<void> _openColorWheelDialog(
    BuildContext context,
    WidgetRef ref,
    _CustomColorRole role,
    Color initialColor,
    Brightness brightness,
  ) async {
    final result = await showDialog<({bool reset, Color? color})>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _CustomColorWheelDialog(
        title: 'Pick ${_roleLabel(role)} Color',
        initialColor: initialColor,
        quickPalettes: _swatchesFor(role, brightness),
      ),
    );
    if (result == null) return;
    if (result.reset) {
      _setRoleColor(ref, role, null);
    } else if (result.color != null) {
      _setRoleColor(ref, role, result.color);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(userPreferencesProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final notifier = ref.read(userPreferencesProvider.notifier);
    const orderedRoles = [
      _CustomColorRole.background,
      _CustomColorRole.foreground,
      _CustomColorRole.accent,
      _CustomColorRole.secondary,
      _CustomColorRole.text,
      _CustomColorRole.border,
      _CustomColorRole.shadow,
    ];

    final isCustomActive = prefs.customThemeEnabled;

    return Container(
      key: const Key('custom_colors_section'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow.withValues(alpha: 0.65),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(
          color: isCustomActive
              ? cs.primary.withValues(alpha: 0.55)
              : cs.outlineVariant.withValues(alpha: 0.42),
          width: isCustomActive ? 1.25 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.16),
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                    context,
                    compact: true,
                  ),
                ),
                child: Icon(
                  Symbols.palette,
                  size: 16,
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _studioSectionTitle(
                  context,
                  'Custom Theme Builder & Color Picker',
                ),
              ),
              Switch(
                key: const Key('custom_theme_enabled_switch'),
                value: isCustomActive,
                onChanged: (val) {
                  if (val && !prefs.hasSavedCustomColor) {
                    notifier.applySeededCustomPalette(
                      background: cs.surface,
                      foreground: cs.surfaceContainer,
                      accent: cs.primary,
                      secondary: cs.secondary,
                      text: cs.onSurface,
                      border: cs.outlineVariant,
                      shadow: cs.primary,
                    );
                  } else {
                    notifier.setCustomThemeEnabled(val);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Customize your own theme colors with instant color pickers for background, foreground, accent, secondary accent, text, border, and shadow!',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth = constraints.maxWidth >= 760
                  ? (constraints.maxWidth - 24) / 4
                  : (constraints.maxWidth >= 460
                        ? (constraints.maxWidth - 16) / 3
                        : (constraints.maxWidth - 8) / 2);
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: orderedRoles.map((role) {
                  final saved = _savedFor(role, prefs);
                  final displayColor = saved ?? _effectiveColorFor(role, cs);
                  final hexLabel = AppColors.formatHexColor(displayColor);
                  final isCustomized = isCustomActive && saved != null;

                  return SizedBox(
                    width: tileWidth,
                    child: InkWell(
                      key: Key('custom_color_role_${role.name}'),
                      onTap: () => _openColorWheelDialog(
                        context,
                        ref,
                        role,
                        displayColor,
                        theme.brightness,
                      ),
                      borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLowest.withValues(alpha: 0.55),
                          borderRadius:
                              AniSurfaceStyle.inputBorderRadiusOf(context),
                          border: Border.all(
                            color: isCustomized
                                ? cs.primary.withValues(alpha: 0.65)
                                : cs.outlineVariant.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: displayColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: cs.outlineVariant.withValues(alpha: 0.75),
                                  width: 1.1,
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _roleLabel(role),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    hexLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w700,
                                      color: isCustomized
                                          ? cs.primary
                                          : cs.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AniButton.outline(
                key: const Key('custom_colors_seed_preset_btn'),
                onPressed: () {
                  notifier.applySeededCustomPalette(
                    background: cs.surface,
                    foreground: cs.surfaceContainer,
                    accent: cs.primary,
                    secondary: cs.secondary,
                    text: cs.onSurface,
                    border: cs.outlineVariant,
                    shadow: cs.primary,
                  );
                  InAppNotification.info(
                    context,
                    'Seeded custom palette from active preset.',
                  );
                },
                icon: Symbols.palette,
                label: 'Seed from Current Preset',
                size: AniButtonSize.small,
              ),
              AniButton.ghost(
                key: const Key('custom_colors_reset_all_btn'),
                onPressed: () {
                  notifier.clearAllCustomColors();
                  InAppNotification.info(
                    context,
                    'Custom theme colors reset to preset defaults.',
                  );
                },
                icon: Symbols.restart_alt,
                label: 'Reset Defaults',
                size: AniButtonSize.small,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CustomColorWheelDialog extends StatefulWidget {
  final String title;
  final Color initialColor;
  final List<Color> quickPalettes;

  const _CustomColorWheelDialog({
    required this.title,
    required this.initialColor,
    required this.quickPalettes,
  });

  @override
  State<_CustomColorWheelDialog> createState() =>
      _CustomColorWheelDialogState();
}

class _CustomColorWheelDialogState extends State<_CustomColorWheelDialog> {
  late double _hue;
  late double _saturation;
  late double _brightness;
  late double _alpha;
  late final TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController();
    _loadFromColor(widget.initialColor, syncField: true);
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  Color get _currentColor {
    final base = HSVColor.fromAHSV(
      1.0,
      _hue,
      _saturation,
      _brightness,
    ).toColor();
    return base.withValues(alpha: _alpha);
  }

  void _loadFromColor(Color color, {required bool syncField}) {
    final hsv = HSVColor.fromColor(color);
    _hue = hsv.hue;
    _saturation = hsv.saturation;
    _brightness = hsv.value;
    _alpha = color.a;
    if (syncField) {
      _syncHexText(color);
    }
  }

  void _syncHexText(Color color) {
    final formatted = AppColors.formatHexColor(color, includeAlpha: true);
    if (_hexController.text != formatted) {
      _hexController.text = formatted;
    }
  }

  void _onHexEdited(String raw) {
    final parsed = AppColors.tryParseHexColor(raw);
    if (parsed == null) return;
    setState(() {
      _loadFromColor(parsed, syncField: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final selectedColor = _currentColor;
    final pureHueColor = HSVColor.fromAHSV(1.0, _hue, _saturation, 1.0)
        .toColor();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(context),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
            boxShadow: AppShadows.elevation2(context),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: selectedColor.withValues(alpha: 0.18),
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                          context,
                          compact: true,
                        ),
                      ),
                      child: Icon(
                        Symbols.palette,
                        size: 18,
                        color: selectedColor.computeLuminance() > 0.4
                            ? selectedColor
                            : cs.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Drag on chromatic wheel or slide alpha',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Symbols.close, size: 18),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Interactive Chromatic Color Wheel
                Center(
                  child: _ChromaticColorWheel(
                    key: const Key('chromatic_color_wheel'),
                    size: 176,
                    hue: _hue,
                    saturation: _saturation,
                    selectedColor: selectedColor,
                    onChanged: (h, s) {
                      setState(() {
                        _hue = h;
                        _saturation = s;
                        if (_brightness < 0.08) _brightness = 1.0;
                        _syncHexText(_currentColor);
                      });
                    },
                  ),
                ),
                const SizedBox(height: 14),

                // Brightness slider
                Row(
                  children: [
                    Icon(Symbols.wb_sunny, size: 15, color: cs.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Text(
                      'Brightness',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(_brightness * 100).round()}%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _ColorBarSlider(
                  key: const Key('color_wheel_brightness_slider'),
                  value: _brightness,
                  trackDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      colors: [Colors.black, pureHueColor],
                    ),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.45),
                      width: 0.8,
                    ),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _brightness = val;
                      _syncHexText(_currentColor);
                    });
                  },
                ),
                const SizedBox(height: 10),

                // Opacity / Alpha slider
                Row(
                  children: [
                    Icon(Symbols.opacity, size: 15, color: cs.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Text(
                      'Opacity / Alpha',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(_alpha * 100).round()}%',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: CustomPaint(
                        size: const Size(double.infinity, 14),
                        painter: _CheckerboardPainter(),
                      ),
                    ),
                    _ColorBarSlider(
                      key: const Key('color_wheel_alpha_slider'),
                      value: _alpha,
                      trackDecoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          colors: [
                            selectedColor.withValues(alpha: 0.0),
                            selectedColor.withValues(alpha: 1.0),
                          ],
                        ),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                      onChanged: (val) {
                        setState(() {
                          _alpha = val;
                          _syncHexText(_currentColor);
                        });
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Color preview + hex box + copy
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 38,
                      decoration: BoxDecoration(
                        color: selectedColor,
                        borderRadius: AniSurfaceStyle.inputBorderRadiusOf(
                          context,
                        ),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerLowest.withValues(
                            alpha: 0.6,
                          ),
                          borderRadius: AniSurfaceStyle.inputBorderRadiusOf(
                            context,
                          ),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: AniInputScrollGuard(
                                child: TextField(
                                  key: const Key('color_wheel_hex_input'),
                                  controller: _hexController,
                                  scrollPhysics: aniInputScrollPhysics,
                                  onChanged: _onHexEdited,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                  ),
                                  decoration: aniBorderlessInputDecoration(),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy hex color',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 28,
                                height: 28,
                              ),
                              icon: Icon(
                                Symbols.content_copy,
                                size: 15,
                                color: cs.onSurfaceVariant,
                              ),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: _hexController.text),
                                );
                                if (context.mounted) {
                                  InAppNotification.info(
                                    context,
                                    'Copied ${_hexController.text}',
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Quick Palettes
                Text(
                  'Quick Palettes',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: widget.quickPalettes.map((swatch) {
                    final isMatch =
                        swatch.toARGB32() == selectedColor.toARGB32();
                    return InkWell(
                      onTap: () {
                        setState(() {
                          _loadFromColor(swatch, syncField: true);
                        });
                      },
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: swatch,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isMatch
                                ? cs.primary
                                : cs.outlineVariant.withValues(alpha: 0.6),
                            width: isMatch ? 2.2 : 1.0,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Bottom actions: Reset | Cancel | Apply Color
                Row(
                  children: [
                    AniButton.ghost(
                      key: const Key('color_wheel_reset_btn'),
                      onPressed: () =>
                          Navigator.of(context).pop((reset: true, color: null)),
                      icon: Symbols.restart_alt,
                      label: 'Reset',
                      size: AniButtonSize.small,
                    ),
                    const Spacer(),
                    AniButton.outline(
                      onPressed: () => Navigator.of(context).pop(),
                      label: 'Cancel',
                      size: AniButtonSize.small,
                    ),
                    const SizedBox(width: 8),
                    AniButton.primary(
                      key: const Key('color_wheel_apply_btn'),
                      onPressed: () => Navigator.of(context).pop(
                        (reset: false, color: selectedColor),
                      ),
                      label: 'Apply Color',
                      size: AniButtonSize.small,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChromaticColorWheel extends StatelessWidget {
  final double size;
  final double hue;
  final double saturation;
  final Color selectedColor;
  final void Function(double hue, double saturation) onChanged;

  const _ChromaticColorWheel({
    super.key,
    required this.size,
    required this.hue,
    required this.saturation,
    required this.selectedColor,
    required this.onChanged,
  });

  void _handlePosition(Offset localPos) {
    final radius = size / 2;
    final dx = localPos.dx - radius;
    final dy = localPos.dy - radius;
    final dist = math.sqrt(dx * dx + dy * dy);
    final nextSat = (dist / radius).clamp(0.0, 1.0);
    var angleDeg = math.atan2(dy, dx) * 180 / math.pi;
    if (angleDeg < 0) angleDeg += 360.0;
    onChanged(angleDeg % 360.0, nextSat);
  }

  @override
  Widget build(BuildContext context) {
    final radius = size / 2;
    final rad = hue * math.pi / 180.0;
    final thumbDist = saturation * (radius - 9);
    final thumbOffset = Offset(
      radius + thumbDist * math.cos(rad),
      radius + thumbDist * math.sin(rad),
    );

    return GestureDetector(
      onPanStart: (d) => _handlePosition(d.localPosition),
      onPanUpdate: (d) => _handlePosition(d.localPosition),
      onTapDown: (d) => _handlePosition(d.localPosition),
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _ChromaticWheelPainter(
            thumbOffset: thumbOffset,
            thumbColor: selectedColor.withValues(alpha: 1.0),
          ),
        ),
      ),
    );
  }
}

class _ChromaticWheelPainter extends CustomPainter {
  final Offset thumbOffset;
  final Color thumbColor;

  const _ChromaticWheelPainter({
    required this.thumbOffset,
    required this.thumbColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final sweepPaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xFFFF0000),
          Color(0xFFFFFF00),
          Color(0xFF00FF00),
          Color(0xFF00FFFF),
          Color(0xFF0000FF),
          Color(0xFFFF00FF),
          Color(0xFFFF0000),
        ],
      ).createShader(rect);
    canvas.drawCircle(center, radius, sweepPaint);

    final whiteFade = Paint()
      ..shader = const RadialGradient(
        colors: [Colors.white, Color(0x00FFFFFF)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, whiteFade);

    canvas.drawCircle(
      thumbOffset,
      8.5,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(
      thumbOffset,
      7.5,
      Paint()..color = thumbColor,
    );
    canvas.drawCircle(
      thumbOffset,
      7.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _ChromaticWheelPainter oldDelegate) =>
      oldDelegate.thumbOffset != thumbOffset ||
      oldDelegate.thumbColor != thumbColor;
}

class _ColorBarSlider extends StatelessWidget {
  final double value;
  final BoxDecoration trackDecoration;
  final ValueChanged<double> onChanged;

  const _ColorBarSlider({
    super.key,
    required this.value,
    required this.trackDecoration,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(height: 14, decoration: trackDecoration),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 14,
            activeTrackColor: Colors.transparent,
            inactiveTrackColor: Colors.transparent,
            thumbColor: Colors.white,
            overlayColor: Colors.white.withValues(alpha: 0.18),
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 8.5,
              elevation: 2,
            ),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            value: value.clamp(0.0, 1.0),
            min: 0.0,
            max: 1.0,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _CheckerboardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const cell = 5.0;
    final dark = Paint()..color = const Color(0xFF334155);
    final light = Paint()..color = const Color(0xFF475569);
    for (double x = 0; x < size.width; x += cell) {
      for (double y = 0; y < size.height; y += cell) {
        final isEven = (((x / cell).floor() + (y / cell).floor()) % 2) == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, cell, cell),
          isEven ? dark : light,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Shared surface shadow depth control across cards, modals, menus, and chrome.
class StudioShadowDepthSection extends ConsumerWidget {
  const StudioShadowDepthSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shadowMode = ref.watch(
      userPreferencesProvider.select((p) => p.shadowMode),
    );
    final notifier = ref.read(userPreferencesProvider.notifier);

    return Column(
      key: const Key('shadow_depth_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _studioSectionTitle(context, 'Surface Shadows'),
        const SizedBox(height: 4),
        Text(
          'Control ambient elevation shadows on cards, menus, dialogs, and chrome.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StudioOptionCard(
                key: const Key('shadow_mode_none'),
                title: 'Off',
                subtitle: 'Flat 0% shadow',
                selected: shadowMode == 'none',
                onTap: () => notifier.setShadowMode('none'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('shadow_mode_subtle'),
                title: 'Subtle',
                subtitle: 'Soft 55% depth',
                selected: shadowMode == 'subtle',
                onTap: () => notifier.setShadowMode('subtle'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('shadow_mode_standard'),
                title: 'Standard',
                subtitle: 'Balanced 100%',
                selected: shadowMode == 'standard',
                onTap: () => notifier.setShadowMode('standard'),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('shadow_mode_elevated'),
                title: 'Elevated',
                subtitle: 'Rich 155% depth',
                selected: shadowMode == 'elevated',
                onTap: () => notifier.setShadowMode('elevated'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Shared global font-weight boost selector (+0 to +300) applied across TextTheme.
class StudioFontWeightSection extends ConsumerWidget {
  const StudioFontWeightSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(
      userPreferencesProvider.select((p) => p.fontWeightStep),
    );
    final notifier = ref.read(userPreferencesProvider.notifier);

    return Column(
      key: const Key('font_weight_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _studioSectionTitle(context, 'Font Weight Strength'),
        const SizedBox(height: 4),
        Text(
          'Increase interface font thickness globally for sharper legibility.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StudioOptionCard(
                key: const Key('font_weight_step_0'),
                title: 'Default',
                subtitle: 'Standard weights',
                selected: step == 0,
                onTap: () => notifier.setFontWeightStep(0),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('font_weight_step_1'),
                title: 'Medium',
                subtitle: '+100 weight',
                selected: step == 1,
                onTap: () => notifier.setFontWeightStep(1),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('font_weight_step_2'),
                title: 'SemiBold',
                subtitle: '+200 weight',
                selected: step == 2,
                onTap: () => notifier.setFontWeightStep(2),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('font_weight_step_3'),
                title: 'Bold',
                subtitle: '+300 weight',
                selected: step == 3,
                onTap: () => notifier.setFontWeightStep(3),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Shared layout density, corner geometry, content width, and launch tab controls.
class StudioWorkspaceLayoutSection extends ConsumerWidget {
  const StudioWorkspaceLayoutSection({super.key});

  static const Map<String, String> _launchRouteLabels = {
    '/discover': 'Discover Overview',
    '/feed': 'Anime Feed & News',
    '/social': 'Social Community',
    '/search': 'Catalog Search',
    '/watchlist': 'My Watchlist',
    '/schedule': 'Airing Schedule',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(userPreferencesProvider);
    final notifier = ref.read(userPreferencesProvider.notifier);
    final flags = ref.watch(featureFlagsProvider);
    final showCanvasWidth = SettingAvailability.supportsContentWidthToggle(context);
    final availableRoutes = SettingAvailability.availableLaunchRoutes(flags);
    final effectiveLaunchRoute = availableRoutes.contains(prefs.defaultLaunchRoute)
        ? prefs.defaultLaunchRoute
        : availableRoutes.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _studioSectionTitle(context, 'Information Density'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StudioOptionCard(
                title: 'Compact',
                subtitle: 'Tighter spacing & rows',
                selected: prefs.densityMode == 'compact',
                onTap: () => notifier.setDensityMode('compact'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                title: 'Comfortable',
                subtitle: 'Balanced standard layout',
                selected: prefs.densityMode == 'comfortable',
                onTap: () => notifier.setDensityMode('comfortable'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                title: 'Spacious',
                subtitle: 'Generous breathing room',
                selected: prefs.densityMode == 'spacious',
                onTap: () => notifier.setDensityMode('spacious'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _studioSectionTitle(context, 'Grid Card Size'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StudioOptionCard(
                key: const Key('grid_card_size_compact'),
                title: 'Small Grid',
                subtitle: 'Dense tiles, more columns',
                selected: prefs.gridCardSize == 'compact',
                onTap: () => notifier.setGridCardSize('compact'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('grid_card_size_default'),
                title: 'Default (Discover)',
                subtitle: 'Matches Discover size',
                selected: prefs.gridCardSize == 'default',
                onTap: () => notifier.setGridCardSize('default'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('grid_card_size_large'),
                title: 'Large Grid',
                subtitle: 'Wider showcase posters',
                selected: prefs.gridCardSize == 'large',
                onTap: () => notifier.setGridCardSize('large'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _studioSectionTitle(context, 'List Card Size'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StudioOptionCard(
                key: const Key('list_card_size_compact'),
                title: 'Compact Rows',
                subtitle: 'Slimmer thumbs & tight rows',
                selected: prefs.listCardSize == 'compact',
                onTap: () => notifier.setListCardSize('compact'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('list_card_size_default'),
                title: 'Standard Rows',
                subtitle: 'Balanced list cards',
                selected: prefs.listCardSize == 'default',
                onTap: () => notifier.setListCardSize('default'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _StudioOptionCard(
                key: const Key('list_card_size_large'),
                title: 'Large Rows',
                subtitle: 'Bigger art & roomy text',
                selected: prefs.listCardSize == 'large',
                onTap: () => notifier.setListCardSize('large'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _studioSectionTitle(context, 'Corner Geometry & Border Radius'),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final presets = [
              (
                key: 'corner_style_sharp',
                value: 'sharp',
                title: 'Sharp Technical',
                subtitle: 'Precision 3-4px corners',
              ),
              (
                key: 'corner_style_subtle',
                value: 'subtle',
                title: 'Subtle Crisp',
                subtitle: 'Refined 6-10px corners',
              ),
              (
                key: 'corner_style_standard',
                value: 'standard',
                title: 'Modern Enterprise',
                subtitle: 'Balanced 10-18px corners',
              ),
              (
                key: 'corner_style_soft',
                value: 'soft',
                title: 'Soft Rounded',
                subtitle: 'Plush 14-22px corners',
              ),
              (
                key: 'corner_style_pill',
                value: 'pill',
                title: 'Fluid Pill',
                subtitle: 'Full curved geometry',
              ),
            ];
            final isWide = constraints.maxWidth >= 680;
            if (isWide) {
              return Row(
                children: [
                  for (var i = 0; i < presets.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _StudioOptionCard(
                        key: Key(presets[i].key),
                        title: presets[i].title,
                        subtitle: presets[i].subtitle,
                        selected: prefs.cornerStyle == presets[i].value,
                        onTap: () => notifier.setCornerStyle(presets[i].value),
                      ),
                    ),
                  ],
                ],
              );
            }
            final colCount = constraints.maxWidth >= 420 ? 3 : 2;
            const spacing = 8.0;
            final itemWidth =
                (constraints.maxWidth - spacing * (colCount - 1)) / colCount;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final preset in presets)
                  SizedBox(
                    width: itemWidth,
                    child: _StudioOptionCard(
                      key: Key(preset.key),
                      title: preset.title,
                      subtitle: preset.subtitle,
                      selected: prefs.cornerStyle == preset.value,
                      onTap: () => notifier.setCornerStyle(preset.value),
                    ),
                  ),
              ],
            );
          },
        ),
        if (showCanvasWidth) ...[
          const SizedBox(height: 16),
          _studioSectionTitle(context, 'Content Canvas Max-Width'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _StudioOptionCard(
                  title: 'Contained (1400px)',
                  subtitle: 'Centers content on ultra-wide screens for focused scanning.',
                  selected: prefs.contentWidthMode == 'contained',
                  onTap: () => notifier.setContentWidthMode('contained'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StudioOptionCard(
                  title: 'Fluid Full-Bleed (100%)',
                  subtitle: 'Fills entire monitor width for large catalog grids & logs.',
                  selected: prefs.contentWidthMode == 'full',
                  onTap: () => notifier.setContentWidthMode('full'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _studioSectionTitle(context, 'Default Launch Workspace Tab'),
        const SizedBox(height: 4),
        Text(
          'Used when launching the app cleanly without a notification deep-link.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        AniDropdown<String>(
          value: effectiveLaunchRoute,
          width: double.infinity,
          prefixIcon: Symbols.home,
          items: availableRoutes
              .map(
                (route) => AniDropdownItem<String>(
                  value: route,
                  label: _launchRouteLabels[route] ?? route,
                ),
              )
              .toList(),
          onChanged: notifier.setDefaultLaunchRoute,
        ),
      ],
    );
  }
}

/// Shared curated 1-click studio recipes, JSON export/import, and optional reset action.
class StudioRecipesAndJsonSection extends ConsumerStatefulWidget {
  final bool showResetButton;

  const StudioRecipesAndJsonSection({
    super.key,
    this.showResetButton = false,
  });

  @override
  ConsumerState<StudioRecipesAndJsonSection> createState() =>
      _StudioRecipesAndJsonSectionState();
}

class _StudioRecipesAndJsonSectionState
    extends ConsumerState<StudioRecipesAndJsonSection> {
  final TextEditingController _importJsonController = TextEditingController();

  @override
  void dispose() {
    _importJsonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final notifier = ref.read(userPreferencesProvider.notifier);
    ref.watch(userPreferencesProvider);
    final exportedJson = notifier.exportStudioThemeJson();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _studioSectionTitle(context, 'Curated Studio Configurations'),
        const SizedBox(height: 4),
        Text(
          'Apply coordinated theme, geometry, typography, and motion presets in one click.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        ..._studioRecipes.map((recipe) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () {
                final ok = notifier.importStudioThemeJson(
                  '{"theme_mode": "${recipe.patch['theme_mode']}", '
                  '"theme_preset_id": "${recipe.patch['theme_preset_id']}", '
                  '"custom_accent_hex": null, '
                  '"oled_mode": ${recipe.patch['oled_mode']}, '
                  '"high_contrast_mode": ${recipe.patch['high_contrast_mode']}, '
                  '"density_mode": "${recipe.patch['density_mode']}", '
                  '"corner_style": "${recipe.patch['corner_style']}", '
                  '"content_width_mode": "${recipe.patch['content_width_mode']}", '
                  '"glassmorphism_enabled": ${recipe.patch['glassmorphism_enabled']}, '
                  '"glass_transparency": ${recipe.patch['glass_transparency']}, '
                  '"font_family_id": "${recipe.patch['font_family_id']}", '
                  '"font_scale": ${recipe.patch['font_scale']}, '
                  '"tabular_numerals": ${recipe.patch['tabular_numerals']}, '
                  '"reduced_motion": ${recipe.patch['reduced_motion']}}',
                );
                if (ok) {
                  InAppNotification.success(
                    context,
                    'Applied "${recipe.title}" studio configuration',
                  );
                }
              },
              borderRadius: BorderRadius.circular(
                AniSurfaceStyle.inputRadiusOf(context),
              ),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.30),
                  borderRadius: BorderRadius.circular(
                    AniSurfaceStyle.inputRadiusOf(context),
                  ),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.14),
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                          context,
                          compact: true,
                        ),
                      ),
                      child: Icon(recipe.icon, size: 18, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            recipe.title,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            recipe.subtitle,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Icon(Symbols.arrow_forward, size: 16, color: cs.primary),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _studioSectionTitle(context, 'Shareable Theme JSON')),
            AniButton.tonal(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: exportedJson));
                if (context.mounted) {
                  InAppNotification.success(
                    context,
                    'Studio theme JSON copied to clipboard',
                  );
                }
              },
              icon: Symbols.content_copy,
              label: 'Copy JSON',
              size: AniButtonSize.small,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLowest.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(
              AniSurfaceStyle.inputRadiusOf(context),
            ),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: SelectableText(
            exportedJson,
            style: TextStyle(
              fontSize: 10.5,
              fontFamily: 'monospace',
              color: cs.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
        const SizedBox(height: 14),
        _studioSectionTitle(context, 'Import Theme JSON'),
        const SizedBox(height: 6),
        AniTextField(
          controller: _importJsonController,
          hintText: '{"theme_mode": "dark", "density_mode": "compact", ...}',
          maxLines: 3,
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: widget.showResetButton
                ? WrapAlignment.spaceBetween
                : WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.showResetButton)
                AniButton.ghost(
                  onPressed: () {
                    notifier.resetWorkspaceStudioDefaults();
                    InAppNotification.info(
                      context,
                      'Personalization settings reset to defaults',
                    );
                  },
                  icon: Symbols.restart_alt,
                  label: 'Reset to Defaults',
                  size: AniButtonSize.small,
                ),
              AniButton.primary(
                onPressed: () {
                  final ok = notifier.importStudioThemeJson(
                    _importJsonController.text,
                  );
                  if (!ok) {
                    InAppNotification.error(
                      context,
                      'Invalid theme JSON. Check formatting and keys.',
                    );
                    return;
                  }
                  _importJsonController.clear();
                  InAppNotification.success(
                    context,
                    'Imported studio theme configuration',
                  );
                },
                icon: Symbols.upload,
                label: 'Apply Imported JSON',
                size: AniButtonSize.small,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
