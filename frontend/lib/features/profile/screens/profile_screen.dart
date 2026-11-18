import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/features/profile/widgets/taste_dna_radar_chart.dart';
import 'package:anitrack/features/profile/widgets/user_behavior_insights_sheet.dart';
import 'package:anitrack/features/profile/widgets/anime_wrapped_sheet.dart';
import 'package:anitrack/features/reports/widgets/report_issue_dialog.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {

  ({String rank, int nextThreshold, double progress}) _calculateRank(int episodes) {
    if (episodes < 25) {
      return (rank: 'Anime Novice', nextThreshold: 25, progress: episodes / 25.0);
    } else if (episodes < 100) {
      return (rank: 'Anime Apprentice', nextThreshold: 100, progress: (episodes - 25) / 75.0);
    } else if (episodes < 300) {
      return (rank: 'Seasoned Otaku', nextThreshold: 300, progress: (episodes - 100) / 200.0);
    } else if (episodes < 700) {
      return (rank: 'Anime Veteran', nextThreshold: 700, progress: (episodes - 300) / 400.0);
    } else {
      return (rank: 'Anime Connoisseur', nextThreshold: 1000, progress: 1.0);
    }
  }

  Widget _buildSectionHeader(BuildContext context, String title, IconData icon) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8, top: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsCard(BuildContext context, {required List<Widget> children}) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: children,
        ),
      ),
    );
  }

  Widget _buildOtakuStatsCard(BuildContext context, WatchlistStatsModel stats) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  context,
                  icon: Symbols.schedule,
                  value: '${stats.daysWatched.toStringAsFixed(1)}d',
                  label: 'Days Watched',
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  context,
                  icon: Symbols.hourglass_top,
                  value: '${stats.hoursWatched.toStringAsFixed(0)}h',
                  label: 'Hours Watched',
                  color: Colors.cyan,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  context,
                  icon: Symbols.movie,
                  value: '${stats.totalEpisodes}',
                  label: 'Episodes',
                  color: Colors.green,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  context,
                  icon: Symbols.leaderboard,
                  value: stats.meanScore != null
                      ? stats.meanScore!.toStringAsFixed(1)
                      : '—',
                  label: 'Mean Score',
                  color: Colors.amber,
                ),
              ),
            ],
          ),
          if (stats.byFormat.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(height: 1, thickness: 0.5),
            const SizedBox(height: 12),
            Text(
              'Format Breakdown',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: stats.byFormat.entries.map((e) {
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color:
                          colorScheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        e.key,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${e.value}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricTile(
    BuildContext context, {
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showImportDialog(BuildContext context) {
    final textController = TextEditingController();
    bool isImporting = false;

    AniDialog.show(
      context: context,
      icon: Symbols.upload_file,
      title: 'Import Anime Watchlist',
      subtitle: 'Paste exported JSON backup or formatted anime list',
      maxWidth: 520,
      child: StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: textController,
                maxLines: 7,
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: '[\n  {\n    "title": "Death Note",\n    "status": "COMPLETED",\n    "progress": 37,\n    "score": 9.5\n  }\n]',
                  hintStyle: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AniButton.ghost(
                    size: AniButtonSize.small,
                    icon: Symbols.content_paste,
                    label: 'Paste from Clipboard',
                    onPressed: () async {
                      final data = await Clipboard.getData(Clipboard.kTextPlain);
                      if (data?.text != null && dialogCtx.mounted) {
                        setDialogState(() => textController.text = data!.text!);
                      }
                    },
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AniButton.ghost(
                        size: AniButtonSize.small,
                        label: 'Cancel',
                        onPressed: isImporting ? null : () => Navigator.of(dialogCtx).pop(),
                      ),
                      const SizedBox(width: 8),
                      AniButton.primary(
                        size: AniButtonSize.small,
                        label: 'Import List',
                        isLoading: isImporting,
                        onPressed: isImporting
                            ? null
                            : () async {
                                final text = textController.text.trim();
                                if (text.isEmpty) return;

                                List<Map<String, dynamic>> items = [];
                                try {
                                  final decoded = jsonDecode(text);
                                  if (decoded is List) {
                                    items = decoded.whereType<Map<String, dynamic>>().toList();
                                  } else if (decoded is Map<String, dynamic>) {
                                    final rawList = decoded['items'] ?? decoded['watchlist'] ?? [];
                                    if (rawList is List) {
                                      items = rawList.whereType<Map<String, dynamic>>().toList();
                                    }
                                  }
                                } catch (e) {
                                  AniToast.error(
                                    context,
                                    AppErrorFormatter.friendlyMessage(
                                      e,
                                      fallbackSubject: 'import file',
                                    ),
                                  );
                                  return;
                                }

                                if (items.isEmpty) {
                                  AniToast.warning(context, 'No anime items found in JSON');
                                  return;
                                }

                                setDialogState(() => isImporting = true);

                                final result = await ref
                                    .read(watchlistProvider.notifier)
                                    .importWatchlist(items: items);

                                if (dialogCtx.mounted) {
                                  Navigator.of(dialogCtx).pop();
                                }

                                if (context.mounted) {
                                  AniToast.success(
                                    context,
                                    'Imported ${result.imported} anime (${result.failed} skipped)',
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ).whenComplete(textController.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentUser = ref.watch(currentUserProvider);
    final isAuthenticated = currentUser != null;
    final currentThemeMode = ref.watch(themeModeProvider);
    final currentThemePreset = ref.watch(themePresetProvider);
    final isOled = ref.watch(oledModeProvider);
    final currentFont = ref.watch(fontPresetProvider);
    final prefs = ref.watch(userPreferencesProvider);
    final titleLanguage = prefs.titleLanguage;
    final preferredStreaming = prefs.preferredStreaming;
    final autoPlayTrailers = prefs.autoPlayTrailers;
    final watchlistState = ref.watch(watchlistProvider);

    List<WatchlistEntryModel> allItems = [];
    if (watchlistState is WatchlistLoaded) {
      allItems = watchlistState.data.items;
    } else if (watchlistState is WatchlistLoading && watchlistState.cachedData != null) {
      allItems = watchlistState.cachedData!.items;
    }

    final totalEpisodes = allItems.fold<int>(0, (sum, e) => sum + e.progress);
    final rankInfo = _calculateRank(totalEpisodes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile & Settings'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            children: [
              // 1. Anime Otaku Profile Card
              GlassContainer(
                padding: const EdgeInsets.all(16),
                borderRadius: BorderRadius.circular(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: colorScheme.primaryContainer,
                          backgroundImage: currentUser?.avatarUrl != null
                              ? NetworkImage(currentUser!.avatarUrl!)
                              : null,
                          child: currentUser?.avatarUrl == null
                              ? Icon(Symbols.person, size: 34, color: colorScheme.onPrimaryContainer)
                              : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      currentUser?.username ?? 'Anime Explorer',
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: colorScheme.primary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: colorScheme.primary.withValues(alpha: 0.4),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Symbols.workspace_premium, size: 13, color: colorScheme.primary),
                                        const SizedBox(width: 4),
                                        Text(
                                          rankInfo.rank,
                                          style: TextStyle(
                                            color: colorScheme.primary,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                currentUser?.email ?? 'Sign in to sync your anime watchlist across all devices',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (currentUser != null) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: (currentUser.isVerified
                                                ? Colors.green
                                                : Colors.amber)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: (currentUser.isVerified
                                                  ? Colors.green
                                                  : Colors.amber)
                                              .withValues(alpha: 0.4),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            currentUser.isVerified
                                                ? Symbols.verified
                                                : Symbols.mark_email_unread,
                                            size: 12,
                                            color: currentUser.isVerified
                                                ? Colors.green
                                                : Colors.amber,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            currentUser.isVerified ? 'Email Verified' : 'Unverified',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: currentUser.isVerified
                                                  ? Colors.green
                                                  : Colors.amber,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (!currentUser.isVerified)
                                      InkWell(
                                        borderRadius: BorderRadius.circular(4),
                                        onTap: () => context.push('${AppRoutes.verifyEmail}?send=1'),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                          child: Text(
                                            'Verify Now',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.primary,
                                              decoration: TextDecoration.underline,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (!isAuthenticated)
                          AniButton.tonal(
                            size: AniButtonSize.small,
                            icon: Symbols.login,
                            label: 'Sign In',
                            onPressed: () => context.push(AppRoutes.login),
                          )
                        else
                          IconButton.filledTonal(
                            icon: const Icon(Symbols.logout),
                            tooltip: 'Sign Out',
                            onPressed: () async {
                              await ref.read(authStateProvider.notifier).logout();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Progress to Next Rank
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Rank Progression: $totalEpisodes episodes watched',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              '${(rankInfo.progress * 100).clamp(0, 100).toInt()}%',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: rankInfo.progress.clamp(0.05, 1.0),
                            minHeight: 6,
                            backgroundColor: colorScheme.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation(colorScheme.primary),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // 1.5 Otaku Analytics & Watch Time
              _buildSectionHeader(context, 'Otaku Analytics & Watch Time', Symbols.analytics),
              Consumer(
                builder: (context, ref, _) {
                  final statsAsync = ref.watch(watchlistStatsProvider);
                  return statsAsync.when(
                    data: (stats) => _buildOtakuStatsCard(context, stats),
                    loading: () => const ShimmerProfileStatsCard(),
                    error: (err, stack) => _buildOtakuStatsCard(
                      context,
                      WatchlistStatsModel(
                        totalAnime: allItems.length,
                        totalEpisodes: totalEpisodes,
                        daysWatched: (totalEpisodes * 23.5) / 1440.0,
                        hoursWatched: (totalEpisodes * 23.5) / 60.0,
                        meanScore: null,
                        byStatus: {},
                        byGenre: {},
                        byFormat: {},
                      ),
                    ),
                  );
                },
              ),

              // 1.6 Lifetime Anime Wrapped & Receipts Hero Card
              Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colorScheme.primary.withValues(alpha: 0.16),
                      colorScheme.tertiary.withValues(alpha: 0.12),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Symbols.insights, color: colorScheme.onPrimary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LIFETIME ANIME WRAPPED',
                            style: theme.textTheme.labelSmall?.copyWith(
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Your Otaku Passport & Receipts',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Archetypes, peak binge hours, and custom receipts',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    AniButton.primary(
                      size: AniButtonSize.small,
                      icon: Symbols.receipt_long,
                      label: 'Wrapped',
                      onPressed: () => AnimeWrappedSheet.show(context),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // 1.75 Taste DNA & Saved Soundtracks
              _buildSectionHeader(context, 'Anime Taste DNA & Soundtracks', Symbols.radar),
              const TasteDnaRadarCard(),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: AniButton.outline(
                  icon: Symbols.insights,
                  label: 'View Detailed Taste & Activity Insights',
                  onPressed: () => UserBehaviorInsightsSheet.show(context),
                ),
              ),
              const SizedBox(height: 14),
              const SavedOstFavoritesCard(),

              const SizedBox(height: 24),

              // 2. Appearance & Display Settings
              _buildSectionHeader(context, 'Appearance & App Customization', Symbols.palette),
              _buildSettingsCard(
                context,
                children: [
                  // Theme Mode
                  ListTile(
                    leading: Icon(
                      currentThemeMode == ThemeMode.light
                          ? Symbols.light_mode
                          : currentThemeMode == ThemeMode.dark
                              ? Symbols.dark_mode
                              : Symbols.brightness_auto,
                    ),
                    title: const Text('Theme Mode'),
                    subtitle: Text(
                      switch (currentThemeMode) {
                        ThemeMode.dark => 'Dark mode (Aesthetic anime slate)',
                        ThemeMode.light => 'Light mode (Crisp clean)',
                        ThemeMode.system => 'Follow system settings',
                      },
                    ),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () async {
                      final selected = await AniDialog.select<ThemeMode>(
                        context: context,
                        icon: Symbols.palette,
                        title: 'Choose Theme Mode',
                        selectedValue: currentThemeMode,
                        options: [
                          (value: ThemeMode.dark, label: 'Dark Mode', sublabel: 'Deep slate anime aesthetic', icon: Symbols.dark_mode),
                          (value: ThemeMode.light, label: 'Light Mode', sublabel: 'Crisp bright styling', icon: Symbols.light_mode),
                          (value: ThemeMode.system, label: 'System Default', sublabel: 'Follows OS appearance', icon: Symbols.brightness_auto),
                        ],
                      );
                      if (selected != null) {
                        ref.read(themeModeProvider.notifier).setThemeMode(selected);
                      }
                    },
                  ),
                  const Divider(height: 1, thickness: 0.5),

                  // Theme Accent Color Swatches
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Symbols.colorize, size: 20),
                                const SizedBox(width: 12),
                                Text(
                                  'Accent Preset',
                                  style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: currentThemePreset.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                currentThemePreset.name,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: currentThemePreset.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: AppColors.themePresets.map((preset) {
                            final isSel = currentThemePreset.id == preset.id;
                            return Tooltip(
                              message: preset.name,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => ref.read(themePresetProvider.notifier).setPreset(preset),
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: preset.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isSel ? Colors.white : Colors.transparent,
                                      width: isSel ? 2.5 : 0,
                                    ),
                                    boxShadow: isSel
                                        ? [
                                            BoxShadow(
                                              color: preset.primary.withValues(alpha: 0.6),
                                              blurRadius: 8,
                                              spreadRadius: 1,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Builder(
                                    builder: (context) {
                                      final fgOnPreset = preset.primary.computeLuminance() > 0.45
                                          ? const Color(0xFF0F172A)
                                          : Colors.white;
                                      return isSel
                                          ? Center(
                                              child: Icon(Symbols.check, size: 20, color: fgOnPreset),
                                            )
                                          : Center(
                                              child: Icon(preset.icon, size: 16, color: fgOnPreset.withValues(alpha: 0.85)),
                                            );
                                    },
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, thickness: 0.5),

                  // OLED Pure Black Mode Switch
                  SwitchListTile(
                    secondary: const Icon(Symbols.contrast),
                    title: const Text('OLED Pure Black Mode'),
                    subtitle: const Text('Pitch-black (#000000) for OLED panels & infinite contrast'),
                    value: isOled,
                    onChanged: (val) => ref.read(oledModeProvider.notifier).setOledMode(val),
                  ),
                  const Divider(height: 1, thickness: 0.5),

                  // Font Family Selector
                  ListTile(
                    leading: const Icon(Symbols.font_download),
                    title: const Text('Typography & Font Family'),
                    subtitle: Text('${currentFont.name} • ${currentFont.subtitle}'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () async {
                      final selected = await AniDialog.select<FontPresetItem>(
                        context: context,
                        icon: Symbols.font_download,
                        title: 'Choose Typography',
                        subtitle: 'Select font family for titles, text, and labels',
                        selectedValue: currentFont,
                        options: appFontPresets.map((font) => (
                          value: font,
                          label: font.name,
                          sublabel: font.subtitle,
                          icon: Symbols.format_size,
                        )).toList(),
                      );
                      if (selected != null) {
                        ref.read(fontPresetProvider.notifier).setFontPreset(selected);
                      }
                    },
                  ),
                  const Divider(height: 1, thickness: 0.5),

                  // Preferred Title Language
                  ListTile(
                    leading: const Icon(Symbols.translate),
                    title: const Text('Preferred Title Language'),
                    subtitle: Text(titleLanguage == 'Romaji'
                        ? 'Romaji (e.g. Sousou no Frieren)'
                        : titleLanguage == 'English'
                            ? 'English (e.g. Frieren: Beyond Journey\'s End)'
                            : 'Native Japanese (e.g. 葬送のフリーレン)'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () async {
                      final selected = await AniDialog.select<String>(
                        context: context,
                        icon: Symbols.translate,
                        title: 'Title Display Language',
                        selectedValue: titleLanguage,
                        options: [
                          (value: 'Romaji', label: 'Romaji', sublabel: 'e.g. Sousou no Frieren', icon: Symbols.language),
                          (value: 'English', label: 'English', sublabel: 'e.g. Frieren: Beyond Journey\'s End', icon: Symbols.translate),
                          (value: 'Native Japanese', label: 'Native Japanese', sublabel: 'e.g. 葬送のフリーレン', icon: Symbols.edit_note),
                        ],
                      );
                      if (selected != null) {
                        ref.read(userPreferencesProvider.notifier).setTitleLanguage(selected);
                      }
                    },
                  ),
                ],
              ),

              // Live Theme Preview Card
              Container(
                margin: const EdgeInsets.only(top: 14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Symbols.visibility, size: 16, color: colorScheme.primary),
                            const SizedBox(width: 6),
                            Text(
                              'Live Theme & Font Preview',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${currentThemePreset.name} • ${currentFont.name}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 64,
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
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
                                'Sousou no Frieren',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Adventure, Drama, Fantasy • 28 Episodes',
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
                                      borderRadius: BorderRadius.circular(4),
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
                                    label: 'Watching',
                                    onPressed: () => context.push(AppRoutes.watchlist),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // 3. Streaming & Playback Preferences
              _buildSectionHeader(context, 'Streaming & Playback', Symbols.play_circle),
              _buildSettingsCard(
                context,
                children: [
                  ListTile(
                    leading: const Icon(Symbols.live_tv),
                    title: const Text('Preferred Streaming Provider'),
                    subtitle: Text(preferredStreaming),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () async {
                      final selected = await AniDialog.select<String>(
                        context: context,
                        icon: Symbols.live_tv,
                        title: 'Preferred Streaming Provider',
                        selectedValue: preferredStreaming,
                        options: ['Crunchyroll', 'Netflix', 'HIDIVE', 'Hulu', 'YouTube'].map((site) => (
                          value: site,
                          label: site,
                          sublabel: 'Default playback on $site',
                          icon: Symbols.play_circle,
                        )).toList(),
                      );
                      if (selected != null) {
                        ref.read(userPreferencesProvider.notifier).setPreferredStreaming(selected);
                      }
                    },
                  ),
                  const Divider(height: 1, thickness: 0.5),
                  SwitchListTile(
                    secondary: const Icon(Symbols.smart_display),
                    title: const Text('Auto-open Trailers in External Player'),
                    subtitle: const Text('Launch official trailers in YouTube or default browser'),
                    value: autoPlayTrailers,
                    onChanged: (val) {
                      ref.read(userPreferencesProvider.notifier).setAutoPlayTrailers(val);
                    },
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 3.5 Viewing Insights & Privacy Controls
              _buildSectionHeader(context, 'Viewing Insights & Privacy', Symbols.psychology),
              _buildSettingsCard(
                context,
                children: [
                  SwitchListTile(
                    secondary: const Icon(Symbols.insights),
                    title: const Text('Personalized Behavior Learning'),
                    subtitle: const Text(
                      'Learn from searches, dwell time & watchlist habits to improve picks',
                    ),
                    value: prefs.analyticsEnabled,
                    onChanged: (val) {
                      ref.read(userPreferencesProvider.notifier).setAnalyticsEnabled(val);
                      AniToast.info(
                        context,
                        val
                            ? 'Behavior learning enabled'
                            : 'Behavior learning paused — events will not be recorded',
                      );
                    },
                  ),
                  if (isAuthenticated) ...[
                    const Divider(height: 1, thickness: 0.5),
                    Consumer(
                      builder: (context, ref, _) {
                        final insights = ref.watch(myBehaviorInsightsProvider).valueOrNull;
                        final genreNames = insights?.topGenres.take(3).map((g) => g.name).join(', ') ?? '';
                        return ListTile(
                          leading: const Icon(Symbols.query_stats),
                          title: const Text('Learned Behavior & Taste Insights'),
                          subtitle: Text(
                            insights == null || insights.totalEvents == 0
                                ? 'Tap to view your adaptive activity insights & taste archetype'
                                : '${insights.totalEvents} signals · Archetype: ${insights.estimatedTasteArchetype}'
                                    '${genreNames.isNotEmpty ? '\nTop learned: $genreNames' : ''}',
                          ),
                          isThreeLine: insights != null && genreNames.isNotEmpty,
                          trailing: const Icon(Symbols.chevron_right),
                          onTap: () => UserBehaviorInsightsSheet.show(context),
                        );
                      },
                    ),
                    const Divider(height: 1, thickness: 0.5),
                    ListTile(
                      leading: Icon(Symbols.delete_history, color: colorScheme.error),
                      title: const Text('Clear Learned Behavior History'),
                      subtitle: const Text('Wipes stored behavior events & resets learned taste weights'),
                      trailing: const Icon(Symbols.chevron_right),
                      onTap: () async {
                        final confirmed = await AniDialog.confirm(
                          context: context,
                          icon: Symbols.delete_history,
                          title: 'Clear Behavior History?',
                          message: 'Delete all recorded behavioral events and reset your learned recommendations profile?',
                          confirmLabel: 'Clear History',
                          isDestructive: true,
                        );
                        if (!confirmed || !context.mounted) return;
                        try {
                          await ref.read(dioProvider).delete('/analytics/me/history');
                          ref.read(analyticsServiceProvider).setAnalyticsEnabled(prefs.analyticsEnabled);
                          ref.invalidate(myBehaviorInsightsProvider);
                          ref.invalidate(personalizedRecommendationsProvider);
                          ref.read(tasteDnaRevisionProvider.notifier).state++;
                          if (context.mounted) {
                            AniToast.success(context, 'Behavior history cleared');
                          }
                        } catch (e) {
                          if (context.mounted) {
                            AniToast.error(
                              context,
                              AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'behavior history'),
                            );
                          }
                        }
                      },
                    ),
                    const Divider(height: 1, thickness: 0.5),
                    ListTile(
                      leading: Icon(Symbols.person_remove, color: colorScheme.error),
                      title: Text('Delete Account & Personal Data', style: TextStyle(color: colorScheme.error)),
                      subtitle: const Text('Permanently erase account, watchlists, ratings, and cloud records (GDPR)'),
                      trailing: const Icon(Symbols.chevron_right),
                      onTap: () async {
                        final confirmed = await AniDialog.confirm(
                          context: context,
                          icon: Symbols.warning,
                          title: 'Permanently Delete Account?',
                          message: 'This action is irreversible. All your profile records, watchlist entries, ratings, notes, and activity history will be permanently wiped.',
                          confirmLabel: 'Delete Forever',
                          isDestructive: true,
                        );
                        if (!confirmed || !context.mounted) return;
                        try {
                          await ref.read(dioProvider).delete('/auth/me');
                          await ref.read(authStateProvider.notifier).logout();
                          if (context.mounted) {
                            AniToast.success(context, 'Account and personal data successfully deleted');
                            context.go(AppRoutes.login);
                          }
                        } catch (e) {
                          if (context.mounted) {
                            AniToast.error(
                              context,
                              AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'account deletion'),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 20),

              // 4. Data, Cache & Offline Storage
              _buildSectionHeader(context, 'Data & Cache Management', Symbols.cloud_sync),
              _buildSettingsCard(
                context,
                children: [
                  ListTile(
                    leading: const Icon(Symbols.sync),
                    title: const Text('Force Sync Catalog, Settings & Watchlist'),
                    subtitle: Text(
                      !isAuthenticated
                          ? 'Saved locally • sign in for cloud sync'
                          : prefs.isSyncing
                              ? 'Synchronizing preferences and account data...'
                              : prefs.pendingSync
                                  ? 'Local changes waiting for cloud sync'
                                  : 'Settings & watchlist synchronized with cloud account',
                    ),
                    trailing: const Icon(Symbols.refresh),
                    onTap: () async {
                      InAppNotification.refreshing(context);
                      try {
                        await ref.read(userPreferencesProvider.notifier).syncWithServer();
                        await ref
                            .read(dataSyncProvider.notifier)
                            .checkAndSync(reason: 'profile_force_sync', force: true);
                        await ref
                            .read(watchlistProvider.notifier)
                            .fetchWatchlist(force: true);
                        if (!context.mounted) return;
                        final latest = ref.read(watchlistProvider);
                        if (latest is WatchlistError) {
                          InAppNotification.error(context, latest.message);
                        } else {
                          InAppNotification.success(
                            context,
                            'Refreshed successfully',
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          InAppNotification.error(
                            context,
                            AppErrorFormatter.friendlyMessage(
                              e,
                              fallbackSubject: 'watchlist sync',
                            ),
                          );
                        }
                      }
                    },
                  ),
                  const Divider(height: 1, thickness: 0.5),
                  ListTile(
                    leading: const Icon(Symbols.delete_sweep),
                    title: const Text('Clear Offline Image & Detail Cache'),
                    subtitle: const Text('Frees up local disk storage without deleting your saved watchlist'),
                    trailing: AniButton.ghost(
                      size: AniButtonSize.small,
                      label: 'Clear',
                      customColor: Colors.redAccent,
                      onPressed: () async {
                        try {
                          await ref.read(animeCacheBoxProvider).clear();
                          if (context.mounted) {
                            AniToast.success(context, 'Offline anime cache cleared successfully');
                          }
                        } catch (e) {
                          if (context.mounted) {
                            AniToast.error(
                              context,
                              AppErrorFormatter.friendlyMessage(
                                e,
                                fallbackSubject: 'offline cache',
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 5. Backup & Watchlist Migration
              _buildSectionHeader(context, 'Backup & Export', Symbols.download),
              _buildSettingsCard(
                context,
                children: [
                  ListTile(
                    leading: const Icon(Symbols.file_download),
                    title: const Text('Export Watchlist as JSON'),
                    subtitle: const Text('Backup your complete anime tracking records to clipboard'),
                    trailing: const Icon(Symbols.content_copy),
                    onTap: () {
                      final jsonString = jsonEncode({
                        'export_date': DateTime.now().toIso8601String(),
                        'app': 'AniTrack',
                        'version': '1.0.0',
                        'total_items': allItems.length,
                        'watchlist': allItems.map((e) => {
                          'anime_id': e.animeId,
                          'title': e.anime.displayTitle,
                          'status': e.status,
                          'progress': e.progress,
                          'score': e.score,
                        }).toList(),
                      });
                      Clipboard.setData(ClipboardData(text: jsonString));
                      AniToast.success(context, 'Exported ${allItems.length} watchlist items to clipboard');
                    },
                  ),
                  const Divider(height: 1, thickness: 0.5),
                  ListTile(
                    leading: const Icon(Symbols.upload_file),
                    title: const Text('Import Watchlist from JSON'),
                    subtitle: const Text('Restore or migrate anime list from JSON backup'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () => _showImportDialog(context),
                  ),
                  if (isAuthenticated) ...[
                    const Divider(height: 1, thickness: 0.5),
                    ListTile(
                      leading: const Icon(Symbols.download_for_offline),
                      title: const Text('Export Personal Data Archive (GDPR)'),
                      subtitle: const Text('Download your complete profile, ratings, notes, and watchlist data as JSON'),
                      trailing: const Icon(Symbols.content_copy),
                      onTap: () async {
                        try {
                          final res = await ref.read(dioProvider).get('/auth/me/export');
                          final jsonStr = const JsonEncoder.withIndent('  ').convert(res.data);
                          await Clipboard.setData(ClipboardData(text: jsonStr));
                          if (context.mounted) {
                            AniToast.success(context, 'GDPR Personal Data Archive copied to clipboard');
                          }
                        } catch (e) {
                          if (context.mounted) {
                            AniToast.error(
                              context,
                              AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'data export'),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 20),

              // 6. Admin & About
              _buildSectionHeader(context, 'System & Information', Symbols.info),
              _buildSettingsCard(
                context,
                children: [
                  if (currentUser?.isAdmin == true) ...[
                    ListTile(
                      leading: const Icon(Symbols.admin_panel_settings),
                      title: const Text('Admin Dashboard'),
                      subtitle: const Text('Manage catalog items and trigger catalog syncs'),
                      trailing: const Icon(Symbols.chevron_right),
                      onTap: () => context.push(AppRoutes.adminDashboard),
                    ),
                    const Divider(height: 1, thickness: 0.5),
                  ],
                  ListTile(
                    leading: const Icon(Symbols.flag),
                    title: const Text('Report an Issue or Feedback'),
                    subtitle: const Text('Report bugs, UI/UX glitches, data inaccuracies, or ideas'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () => ReportIssueDialog.show(context),
                  ),
                  const Divider(height: 1, thickness: 0.5),
                  ListTile(
                    leading: const Icon(Symbols.policy),
                    title: const Text('Privacy Policy'),
                    subtitle: const Text('How AniTrack protects and processes your data'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () => _showLegalDocDialog(
                      context,
                      title: 'Privacy Policy',
                      content: 'AniTrack respects your privacy. We collect minimal personal data (email, watchlist progress, and preferences) necessary to provide real-time cross-device synchronization. We do not sell your personal data. You retain full ownership and the right to export or delete your personal data at any time via Profile Settings.',
                    ),
                  ),
                  const Divider(height: 1, thickness: 0.5),
                  ListTile(
                    leading: const Icon(Symbols.gavel),
                    title: const Text('Terms of Service'),
                    subtitle: const Text('Usage terms, fair use, and platform policies'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () => _showLegalDocDialog(
                      context,
                      title: 'Terms of Service',
                      content: 'AniTrack is an anime tracking and watchlist platform. All anime artwork, titles, and metadata belong to their respective creators and animation studios, presented under fair use and informational guidelines. By using AniTrack, you agree to respect community guidelines, refrain from abusive behavior, and protect your login credentials.',
                    ),
                  ),
                  const Divider(height: 1, thickness: 0.5),
                  ListTile(
                    leading: const Icon(Symbols.license),
                    title: const Text('Third-Party Open Source Licenses'),
                    subtitle: const Text('View licenses for Flutter, packages, and frameworks'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: AppConstants.appName,
                      applicationVersion: 'v${AppConstants.appVersion}',
                    ),
                  ),
                  const Divider(height: 1, thickness: 0.5),
                  ListTile(
                    leading: const Icon(Symbols.info),
                    title: const Text('About AniTrack'),
                    subtitle: const Text('v1.0.0 • Material Design 3 • Google Sans Flex'),
                    trailing: const Icon(Symbols.chevron_right),
                    onTap: () {
                      showAboutDialog(
                        context: context,
                        applicationName: AppConstants.appName,
                        applicationVersion: 'v${AppConstants.appVersion}',
                        applicationIcon: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: colorScheme.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Center(
                            child: Icon(Symbols.movie, color: Colors.white, size: 28),
                          ),
                        ),
                        children: [
                          const SizedBox(height: 12),
                          const Text(
                            'AniTrack is an anime watchlist platform built with Flutter, FastAPI, and high-performance cloud services.',
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Engineered with offline-first Hive caching, infinite scroll pagination, fluid animations, and multilingual voice cast support.',
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  void _showLegalDocDialog(BuildContext context, {required String title, required String content}) {
    AniDialog.show<void>(
      context: context,
      maxWidth: 500,
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(content, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5)),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerRight,
            child: AniButton.primary(
              label: 'Close',
              size: AniButtonSize.small,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}
