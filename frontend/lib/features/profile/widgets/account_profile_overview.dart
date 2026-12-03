import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/profile/widgets/anime_wrapped_sheet.dart';
import 'package:anitrack/features/profile/widgets/taste_dna_radar_chart.dart';
import 'package:anitrack/features/profile/widgets/user_behavior_insights_sheet.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

/// Pure rank calculation helper based on total episodes watched.
({String rank, int nextThreshold, double progress}) calculateOtakuRank(int episodes) {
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

/// Displays the user's Otaku identity, rank badge, and episode rank progression.
class OtakuProfileRankCard extends ConsumerWidget {
  final UserModel? currentUser;

  const OtakuProfileRankCard({
    super.key,
    required this.currentUser,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final watchlistState = ref.watch(watchlistProvider);

    List<WatchlistEntryModel> allItems = [];
    if (watchlistState is WatchlistLoaded) {
      allItems = watchlistState.data.items;
    } else if (watchlistState is WatchlistLoading && watchlistState.cachedData != null) {
      allItems = watchlistState.cachedData!.items;
    }

    final totalEpisodes = allItems.fold<int>(0, (sum, e) => sum + e.progress);
    final rankInfo = calculateOtakuRank(totalEpisodes);

    return GlassContainer(
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(14),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: colorScheme.surfaceContainerHighest,
                backgroundImage: currentUser?.avatarUrl != null
                    ? NetworkImage(currentUser!.avatarUrl!)
                    : const AssetImage('assets/icons/app_logo.png') as ImageProvider,
              ),
              const SizedBox(width: 14),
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
                      currentUser != null
                          ? '${currentUser!.email} · ${allItems.length} anime tracked'
                          : 'Guest Explorer · ${allItems.length} anime tracked locally',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (currentUser != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    currentUser!.role.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Rank Progression: $totalEpisodes episodes watched',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
    );
  }
}

/// Displays Otaku Analytics, Lifetime Anime Wrapped, Taste DNA, and Saved OST Favorites inside Account Settings.
class AccountAnalyticsAndTasteSection extends ConsumerWidget {
  const AccountAnalyticsAndTasteSection({super.key});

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

  Widget _buildOtakuStatsCard(BuildContext context, WatchlistStatsModel stats) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppSurfaces.cardDecoration(context),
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
                  color: AppColors.adaptAccent(context, Colors.cyan),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricTile(
                  context,
                  icon: Symbols.movie,
                  value: '${stats.totalEpisodes}',
                  label: 'Episodes',
                  color: AppColors.adaptAccent(context, Colors.green),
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
                  color: AppColors.adaptAccent(context, Colors.amber),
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        e.key,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final watchlistState = ref.watch(watchlistProvider);

    List<WatchlistEntryModel> allItems = [];
    if (watchlistState is WatchlistLoaded) {
      allItems = watchlistState.data.items;
    } else if (watchlistState is WatchlistLoading && watchlistState.cachedData != null) {
      allItems = watchlistState.cachedData!.items;
    }

    final totalEpisodes = allItems.fold<int>(0, (sum, e) => sum + e.progress);
    final statsAsync = ref.watch(watchlistStatsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(context, 'Otaku Analytics & Watch Time', Symbols.analytics),
        statsAsync.when(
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
        ),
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
      ],
    );
  }
}
