import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/shell_top_bar_provider.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';
import 'package:anitrack/features/settings/screens/category_settings_screen.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class _SettingSearchEntry {
  final SettingCategory category;
  final String title;
  final String description;
  final IconData icon;
  final String keywords;
  final bool Function(FeatureFlagsState flags)? isAvailable;

  const _SettingSearchEntry({
    required this.category,
    required this.title,
    required this.description,
    required this.icon,
    required this.keywords,
    this.isAvailable,
  });
}

final List<_SettingSearchEntry> _kSettingsSearchIndex = [
  const _SettingSearchEntry(
    category: SettingCategory.account,
    title: 'Otaku Profile, Watch Time & Wrapped',
    description: 'View rank progression, watch time stats, and Anime Wrapped',
    icon: Symbols.person,
    keywords: 'profile rank analytics wrapped watch time account',
  ),
  _SettingSearchEntry(
    category: SettingCategory.account,
    title: 'Sign In, Verification, Sync & Password',
    description: 'Manage authentication, email verification, AniList sync, password reset & sign out',
    icon: Symbols.manage_accounts,
    keywords: 'login sign in sign out password email verified security anilist sync 2fa',
  ),
  _SettingSearchEntry(
    category: SettingCategory.appearance,
    title: 'Theme Mode',
    description: 'Switch between Dark, Light, and System Default brightness',
    icon: Symbols.dark_mode,
    keywords: 'theme mode dark light system brightness appearance',
  ),
  _SettingSearchEntry(
    category: SettingCategory.appearance,
    title: 'Color Palettes, Custom Hex & Contrast',
    description: 'Choose curated dark/light palettes, custom #RRGGBB accent, OLED, and high contrast',
    icon: Symbols.palette,
    keywords: 'color palette preset theme oled pure black accent swatch hex custom contrast',
  ),
  _SettingSearchEntry(
    category: SettingCategory.appearance,
    title: 'Workspace Layout, Card Sizes & Startup',
    description: 'Configure information density, grid & list card size, corner radius, max width, and launch tab',
    icon: Symbols.tune,
    keywords: 'theme studio workspace layout density grid card size list card size compact large discover sharp pill full width 1400px launch tab',
  ),
  _SettingSearchEntry(
    category: SettingCategory.appearance,
    title: 'Typography, Motion & Studio Presets',
    description: 'Configure font family, text size, tabular numerals, reduced motion, language, and JSON presets',
    icon: Symbols.font_download,
    keywords: 'font size text scale typography tabular reduced motion language romaji json preset import export reset',
  ),
  _SettingSearchEntry(
    category: SettingCategory.playback,
    title: 'Preferred Streaming Provider & Trailers',
    description: 'Default streaming platform and automatic trailer launch',
    icon: Symbols.live_tv,
    keywords: 'streaming crunchyroll netflix hidive hulu youtube trailer playback',
  ),
  _SettingSearchEntry(
    category: SettingCategory.content,
    title: 'Safe Mode & 18+ Filtering',
    description: 'Hide or show mature content across Discover and Search',
    icon: Symbols.shield,
    keywords: 'safe mode 18+ nsfw filter adult mature content',
  ),
  _SettingSearchEntry(
    category: SettingCategory.notifications,
    title: 'Notifications, Bells & OS Alerts',
    description: 'Watchlist airing alerts, interest picks, news posts & lead window',
    icon: Symbols.notifications,
    keywords: 'notifications alerts bell watchlist interests news os push schedule',
  ),
  _SettingSearchEntry(
    category: SettingCategory.privacy,
    title: 'Viewing Insights & Taste Learning',
    description: 'Control personalized recommendation analytics and privacy',
    icon: Symbols.psychology,
    keywords: 'privacy analytics learning taste insights telemetry',
  ),
  _SettingSearchEntry(
    category: SettingCategory.storage,
    title: 'Cloud Sync, Cache & JSON Backup',
    description: 'Clear cached media or import/export watchlist JSON backups',
    icon: Symbols.cloud_sync,
    keywords: 'storage cache clear backup export import json sync',
  ),
  _SettingSearchEntry(
    category: SettingCategory.activity,
    title: 'Background Activity & Sync Tasks',
    description: 'Inspect running background catalog and media enrichment tasks',
    icon: Symbols.sync,
    keywords: 'activity background sync queue tasks progress',
  ),
  const _SettingSearchEntry(
    category: SettingCategory.system,
    title: 'System, Reports & Licenses',
    description: 'App version info, feedback reporting, and open-source licenses',
    icon: Symbols.info,
    keywords: 'system version about license legal report bug feedback',
  ),
  _SettingSearchEntry(
    category: SettingCategory.system,
    title: 'Local Network Backend Endpoint',
    description: 'Configure custom LAN or local server host and port',
    icon: Symbols.dns,
    keywords: 'local backend server host ip port lan emulator localhost api',
    isAvailable: (_) => SettingAvailability.supportsLocalBackendConfig(),
  ),
];

/// Desktop master-detail split layout for Settings.
class DesktopSettingsLayout extends ConsumerStatefulWidget {
  final SettingCategory initialCategory;

  const DesktopSettingsLayout({
    super.key,
    this.initialCategory = SettingCategory.appearance,
  });

  @override
  ConsumerState<DesktopSettingsLayout> createState() => _DesktopSettingsLayoutState();
}

class _DesktopSettingsLayoutState extends ConsumerState<DesktopSettingsLayout> {
  late SettingCategory _selectedCategory;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final flags = ref.watch(featureFlagsProvider);
    final visibleCategories = SettingAvailability.visibleCategories(flags: flags);
    final activeCategory = visibleCategories.contains(_selectedCategory)
        ? _selectedCategory
        : visibleCategories.first;
    final trimmedQuery = _searchQuery.trim().toLowerCase();

    final searchMatches = trimmedQuery.isEmpty
        ? const <_SettingSearchEntry>[]
        : _kSettingsSearchIndex.where((item) {
            if (!SettingAvailability.isCategoryAvailable(
              item.category,
              flags: flags,
            )) {
              return false;
            }
            if (item.isAvailable != null && !item.isAvailable!(flags)) {
              return false;
            }
            final catTitle = item.category.localizedTitle(l10n).toLowerCase();
            return item.title.toLowerCase().contains(trimmedQuery) ||
                item.description.toLowerCase().contains(trimmedQuery) ||
                item.keywords.contains(trimmedQuery) ||
                catTitle.contains(trimmedQuery);
          }).toList();

    final topClearance = AniShellTopBarScope.clearanceOf(context);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Settings Sidebar
          Container(
            width: 264,
            color: isDark
                ? cs.surfaceContainerLowest.withValues(alpha: 0.55)
                : cs.surfaceContainerLow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(8, 14 + topClearance, 14, 12),
                  child: Row(
                    children: [
                      IconButton(
                        key: const Key('desktop_settings_back_btn'),
                        tooltip: l10n.back,
                        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                        padding: EdgeInsets.zero,
                        alignment: Alignment.center,
                        icon: Icon(
                          Symbols.arrow_back,
                          size: 20,
                          weight: 600,
                          color: cs.onSurface,
                        ),
                        onPressed: () => navigateBackFromSettings(context, ref),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isDark
                              ? cs.surfaceContainer
                              : cs.surfaceContainerLowest,
                          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                            context,
                            compact: true,
                          ),
                          border: Border.all(
                            color: cs.outlineVariant.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Icon(Symbols.settings, size: 17, color: cs.onSurface),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.settingsTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                    itemCount: visibleCategories.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final cat = visibleCategories[index];
                      final isSelected = activeCategory == cat && trimmedQuery.isEmpty;

                      return AniNavCard(
                        key: Key('desktop_settings_nav_${cat.id}'),
                        icon: cat.icon,
                        title: cat.localizedTitle(l10n),
                        isSelected: isSelected,
                        height: 44,
                        iconSize: 19,
                        fontSize: 13,
                        onTap: () {
                          setState(() {
                            _selectedCategory = cat;
                            if (_searchQuery.isNotEmpty) {
                              _searchController.clear();
                              _searchQuery = '';
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          VerticalDivider(
            width: 1,
            thickness: 1,
            color: cs.outlineVariant.withValues(alpha: 0.25),
          ),

          // Right Settings Content Pane
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top Header Bar with Active Category Title + Search Pill
                Container(
                  padding: EdgeInsets.fromLTRB(24, 12 + topClearance, 24, 10),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: cs.outlineVariant.withValues(alpha: 0.18),
                      ),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: AppMotion.tabDuration,
                          switchInCurve: AppMotion.enterCurve,
                          switchOutCurve: AppMotion.exitCurve,
                          transitionBuilder: (child, animation) => FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.08),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                          layoutBuilder: (currentChild, previousChildren) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              ...previousChildren,
                              ?currentChild,
                            ],
                          ),
                          child: KeyedSubtree(
                            key: ValueKey('${_selectedCategory.name}_${trimmedQuery.isEmpty}'),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  trimmedQuery.isEmpty
                                      ? _selectedCategory.localizedTitle(l10n)
                                      : 'Search Results',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  trimmedQuery.isEmpty
                                      ? _selectedCategory.localizedSubtitle(l10n)
                                      : '${searchMatches.length} matching setting${searchMatches.length == 1 ? '' : 's'} for "$_searchQuery"',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 260,
                        child: AniTextField(
                          controller: _searchController,
                          height: 36,
                          hintText: 'Search all settings...',
                          prefixIcon: Symbols.search,
                          showClearButton: true,
                          onChanged: (val) => setState(() => _searchQuery = val),
                        ),
                      ),
                    ],
                  ),
                ),

                // Centered Scrollable Content Area
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 740),
                        child: AniContentSwitcher(
                          duration: AppMotion.tabDuration,
                          child: trimmedQuery.isNotEmpty
                              ? KeyedSubtree(
                                  key: ValueKey('search_$trimmedQuery'),
                                  child: _buildSearchResults(context, l10n, searchMatches),
                                )
                              : KeyedSubtree(
                                  key: ValueKey(activeCategory),
                                  child: buildSettingCategoryContent(activeCategory),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    dynamic l10n,
    List<_SettingSearchEntry> matches,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (matches.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        decoration: AppSurfaces.cardDecoration(context),
        child: Column(
          children: [
            Icon(Symbols.search_off, size: 32, color: cs.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              'No matching settings found',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Try searching for theme, font, streaming, sync, or privacy.',
              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: AppSurfaces.cardDecoration(context),
      child: ClipRRect(
        borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: matches.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value;
              final isLast = idx == matches.length - 1;
              return Column(
                children: [
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.14),
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                          context,
                          compact: true,
                        ),
                      ),
                      child: Icon(item.icon, size: 18, color: cs.primary),
                    ),
                    title: Text(
                      item.title,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                    subtitle: Text(
                      '${item.category.localizedTitle(l10n)} · ${item.description}',
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    trailing: const Icon(Symbols.chevron_right, size: 18),
                    onTap: () {
                      setState(() {
                        _selectedCategory = item.category;
                        _searchController.clear();
                        _searchQuery = '';
                      });
                    },
                  ),
                  if (!isLast)
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      color: cs.outlineVariant.withValues(alpha: 0.22),
                    ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
