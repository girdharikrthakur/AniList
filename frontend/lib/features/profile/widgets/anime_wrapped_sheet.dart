import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AnimeWrappedSheet extends ConsumerWidget {
  const AnimeWrappedSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AniDialog.show(
      context: context,
      icon: Symbols.insights,
      title: 'Anime Wrapped & Lifetime Journey',
      subtitle: 'Your personalized otaku passport, viewing rhythms, and lifetime receipts',
      maxWidth: 640,
      child: const AnimeWrappedSheet(),
    );
  }

  String _calculateRank(int episodes) {
    if (episodes < 25) return 'Anime Novice';
    if (episodes < 100) return 'Anime Apprentice';
    if (episodes < 300) return 'Seasoned Otaku';
    if (episodes < 700) return 'Anime Veteran';
    return 'Anime Connoisseur';
  }

  String _generateReceiptText({
    required String username,
    required String rank,
    required String archetype,
    required String lifecycleTier,
    required double daysWatched,
    required double hoursWatched,
    required int episodes,
    required double? meanScore,
    required String topGenre,
    required String peakWindow,
    required String preferredDevice,
  }) {
    final now = DateTime.now();
    final dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return '''
========================================
         ANITRACK OTAKU RECEIPT
========================================
ISSUED DATE:       $dateStr
OTAKU PILOT:       $username
OTAKU RANK:        $rank
TASTE ARCHETYPE:   $archetype
LIFECYCLE STATUS:  $lifecycleTier
----------------------------------------
LIFETIME WATCH:    ${daysWatched.toStringAsFixed(1)} Days (${hoursWatched.toStringAsFixed(0)} Hours)
EPISODES CONQUERED: $episodes
AVERAGE SCORE:     ${meanScore != null ? meanScore.toStringAsFixed(1) : 'N/A'} / 10
TOP GENRE:         $topGenre
PEAK BINGE WINDOW: $peakWindow
PRIMARY PLATFORM:  $preferredDevice
========================================
 THANK YOU FOR TRACKING WITH ANITRACK!
========================================''';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentUser = ref.watch(currentUserProvider);
    final statsAsync = ref.watch(watchlistStatsProvider);
    final insightsAsync = ref.watch(myBehaviorInsightsProvider);

    return insightsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: ShimmerAdminListSkeleton(itemCount: 4, shrinkWrap: true),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text('Unable to load lifetime insights: $e'),
        ),
      ),
      data: (insights) {
        final stats = statsAsync.valueOrNull ??
            const WatchlistStatsModel(
              totalAnime: 0,
              totalEpisodes: 0,
              daysWatched: 0.0,
              hoursWatched: 0.0,
              meanScore: null,
              byStatus: {},
              byGenre: {},
              byFormat: {},
            );

        final username = currentUser?.username ?? 'Anime Voyager';
        final rank = _calculateRank(stats.totalEpisodes);
        final archetype = insights?.estimatedTasteArchetype ?? 'Well-Rounded Explorer';
        final lifecycle = insights?.lifecycleTier ?? 'Explorer';
        final topGenreName = (insights?.topGenres.isNotEmpty ?? false)
            ? insights!.topGenres.first.name
            : (stats.byGenre.isNotEmpty ? stats.byGenre.keys.first : 'Action');
        final peakWindow = insights?.peakWindowLabel ?? 'Late Evening (8 PM - 12 AM)';
        final device = insights?.preferredDevice ?? 'Mobile';

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Hero Passport Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      colorScheme.primary.withValues(alpha: 0.20),
                      colorScheme.tertiary.withValues(alpha: 0.12),
                      colorScheme.surfaceContainerHighest.withValues(alpha: 0.40),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: colorScheme.primary,
                          child: Text(
                            username.isNotEmpty ? username[0].toUpperCase() : 'A',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    username,
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: colorScheme.primary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: colorScheme.primary.withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Text(
                                      rank,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'TASTE ARCHETYPE: $archetype',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurfaceVariant,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Icon(Symbols.bolt, size: 12, color: Colors.amber.shade600),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Tier: $lifecycle • ${insights?.daysActive ?? 0} days active',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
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

              const SizedBox(height: 16),

              // 2. Lifetime Metric Pillars Grid
              Row(
                children: [
                  Expanded(
                    child: _metricCard(
                      context,
                      label: 'Watch Time',
                      value: '${stats.daysWatched.toStringAsFixed(1)}d',
                      subvalue: '${stats.hoursWatched.toStringAsFixed(0)} hours',
                      icon: Symbols.schedule,
                      color: Colors.cyan,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricCard(
                      context,
                      label: 'Episodes',
                      value: '${stats.totalEpisodes}',
                      subvalue: '${stats.totalAnime} titles',
                      icon: Symbols.movie,
                      color: Colors.green,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricCard(
                      context,
                      label: 'Mean Score',
                      value: stats.meanScore != null ? stats.meanScore!.toStringAsFixed(1) : '—',
                      subvalue: 'out of 10.0',
                      icon: Symbols.leaderboard,
                      color: Colors.amber,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // 3. Peak Rhythm & Habits
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Symbols.bedtime, size: 16, color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          'Viewing Rhythm & Habits',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Peak Binge Window',
                                style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                peakWindow,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Primary Platform',
                                style: TextStyle(fontSize: 10, color: colorScheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                device,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 4. Top Learned Genre Affinities
              if (insights != null && insights.topGenres.isNotEmpty) ...[
                Text(
                  'Top Genre Galaxy',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ...insights.topGenres.take(4).map((g) {
                  final pct = g.sharePercent.clamp(0.0, 100.0);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              g.name,
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            Text('${pct.toStringAsFixed(0)}%', style: theme.textTheme.bodySmall),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct / 100.0,
                            minHeight: 6,
                            backgroundColor: colorScheme.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation(colorScheme.primary),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 12),
              ],

              // 5. Stylized Otaku Receipt Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Symbols.receipt_long, size: 16, color: colorScheme.primary),
                            const SizedBox(width: 8),
                            Text(
                              'Official Otaku Receipt',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                        AniButton.ghost(
                          size: AniButtonSize.small,
                          icon: Symbols.content_copy,
                          label: 'Copy Receipt',
                          onPressed: () {
                            final text = _generateReceiptText(
                              username: username,
                              rank: rank,
                              archetype: archetype,
                              lifecycleTier: lifecycle,
                              daysWatched: stats.daysWatched,
                              hoursWatched: stats.hoursWatched,
                              episodes: stats.totalEpisodes,
                              meanScore: stats.meanScore,
                              topGenre: topGenreName,
                              peakWindow: peakWindow,
                              preferredDevice: device,
                            );
                            Clipboard.setData(ClipboardData(text: text));
                            AniToast.success(context, 'Otaku receipt copied to clipboard!');
                          },
                        ),
                      ],
                    ),
                    const Divider(height: 12, thickness: 0.5),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${stats.totalEpisodes} episodes • ${stats.daysWatched.toStringAsFixed(1)}d watched • Top: $topGenreName • Peak: $peakWindow',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Widget _metricCard(
    BuildContext context, {
    required String label,
    required String value,
    required String subvalue,
    required IconData icon,
    required Color color,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 6),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: cs.onSurfaceVariant,
            ),
          ),
          Text(
            subvalue,
            style: TextStyle(
              fontSize: 9,
              color: cs.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}
