import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/activity_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/shell_top_bar_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/features/settings/widgets/desktop_settings_layout.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  Widget _buildSectionHeader(BuildContext context, String title, IconData icon) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: colorScheme.primary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCategoriesMenu(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = ref.watch(userPreferencesProvider);
    final themeMode = ref.watch(themeModeProvider);
    final themePreset = ref.watch(themePresetProvider);
    final currentFont = ref.watch(fontPresetProvider);
    final currentUser = ref.watch(currentUserProvider);
    final flags = ref.watch(featureFlagsProvider);
    final visibleCategories = SettingAvailability.visibleCategories(flags: flags);
    final runningTasks = ref.watch(activityProvider).where((t) => t.isRunning).length;

    String getCategorySummary(SettingCategory cat) {
      switch (cat) {
        case SettingCategory.account:
          if (currentUser == null) return l10n.settingsSummaryGuest;
          final verificationStatus = currentUser.isVerified
              ? l10n.settingsSummaryVerified
              : l10n.settingsSummaryUnverified;
          return l10n.settingsSummaryAccount(currentUser.email, verificationStatus);
        case SettingCategory.appearance:
          final modeStr = switch (themeMode) {
            ThemeMode.dark => l10n.settingsSummaryModeDark,
            ThemeMode.light => l10n.settingsSummaryModeLight,
            ThemeMode.system => l10n.settingsSummaryModeSystem,
          };
          return l10n.settingsSummaryAppearance(
            themePreset.name,
            modeStr,
            currentFont.name,
          );
        case SettingCategory.playback:
          final provider = prefs.preferredStreaming.isNotEmpty
              ? prefs.preferredStreaming
              : l10n.settingsSummaryAuto;
          final autoPlay = prefs.autoPlayTrailers
              ? l10n.settingsSummaryAutoTrailersOn
              : l10n.settingsSummaryAutoTrailersOff;
          return l10n.settingsSummaryPlayback(provider, autoPlay);
        case SettingCategory.content:
          return prefs.filter18Plus
              ? l10n.settingsSummarySafeFiltered
              : l10n.settingsSummarySafeUnfiltered;
        case SettingCategory.notifications:
          final enabledCats = [
            if (prefs.notifyWatchlistEpisodes) 'Watchlist',
            if (prefs.notifyInterests) 'Interests',
            if (prefs.notifyBlogNews) 'News',
          ];
          return enabledCats.isEmpty
              ? 'Alerts muted'
              : '${enabledCats.join(', ')} • ${prefs.notifyLeadMinutes}m lead';
        case SettingCategory.privacy:
          return prefs.analyticsEnabled
              ? l10n.settingsSummaryPrivacyOn
              : l10n.settingsSummaryPrivacyOff;
        case SettingCategory.storage:
          return l10n.settingsSummaryStorage;
        case SettingCategory.activity:
          return runningTasks > 0
              ? l10n.settingsSummaryActivityRunning(runningTasks)
              : l10n.settingsSummaryActivityIdle;
        case SettingCategory.system:
          return l10n.settingsSummarySystem(AppConstants.appVersion);
      }
    }

    return Column(
      children: visibleCategories.asMap().entries.map((entry) {
        final index = entry.key;
        final cat = entry.value;
        final isLast = index == visibleCategories.length - 1;
        final summary = getCategorySummary(cat);

        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
          child: AniNavCard(
            icon: cat.icon,
            title: cat.localizedTitle(l10n),
            subtitle: summary,
            height: 54,
            iconSize: 20,
            fontSize: 13.5,
            trailing: Icon(
              Symbols.chevron_right,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              size: 19,
            ),
            onTap: () => context.push(AppRoutes.settingsRoute(cat.id)),
          ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        navigateBackFromSettings(context, ref);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= AppBreakpoints.compactDesktop) {
            return const DesktopSettingsLayout();
          }

          final topClearance = AniShellTopBarScope.clearanceOf(context);
          return Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16, 16 + topClearance, 16, 16),
                  children: [
                    if (ref.watch(featureFlagsProvider).isCommunityPublicProfilesEnabled &&
                        ref.watch(currentUserProvider) != null) ...[
                      Card(
                        elevation: 0,
                        color: Theme.of(context)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: 0.35),
                        shape: RoundedRectangleBorder(
                          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                        ),
                        child: ListTile(
                          leading: Icon(
                            Symbols.account_circle,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          title: const Text(
                            'View Public Profile',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '@${ref.watch(currentUserProvider)!.username} · Posts, Followers & Custom Banner',
                          ),
                          trailing: const Icon(Symbols.chevron_right),
                          onTap: () => context.push(
                            AppRoutes.userProfileRoute(
                              ref.read(currentUserProvider)!.username,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _buildSectionHeader(context, l10n.settingsAndPreferences, Symbols.tune),
                    _buildSettingsCategoriesMenu(context),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
