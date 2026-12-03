import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/profile/widgets/anime_wrapped_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class UserBehaviorInsightsSheet extends ConsumerWidget {
  const UserBehaviorInsightsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AniDialog.show(
      context: context,
      icon: Symbols.insights,
      title: 'Personal Taste & Activity Insights',
      subtitle: 'Learned implicitly from your viewing history, ratings, and interactions',
      maxWidth: 560,
      child: const UserBehaviorInsightsSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final insightsAsync = ref.watch(myBehaviorInsightsProvider);

    return insightsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: ShimmerAdminListSkeleton(itemCount: 3, shrinkWrap: true),
      ),
      error: (e, _) => ErrorStateWidget.fromError(
        error: e,
        subject: 'behavior insights',
        compact: true,
        onRetry: () => ref.invalidate(myBehaviorInsightsProvider),
      ),
      data: (insights) {
        if (insights == null) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(
              child: Text('Sign in to view your personalized behavior insights.'),
            ),
          );
        }

        final topGenres = insights.topGenres;
        final topIntents = insights.topSearchIntent;

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Archetype Banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colorScheme.primary.withValues(alpha: 0.15),
                      colorScheme.tertiary.withValues(alpha: 0.08),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.25),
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
                      child: const Icon(Symbols.psychology, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ESTIMATED TASTE ARCHETYPE',
                            style: theme.textTheme.labelSmall?.copyWith(
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            insights.estimatedTasteArchetype,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              AniButton.primary(
                icon: Symbols.insights,
                label: 'View Full Anime Wrapped & Receipts',
                onPressed: () {
                  final rootNav = Navigator.of(context, rootNavigator: true);
                  final rootCtx = rootNav.context;
                  rootNav.maybePop();
                  if (rootCtx.mounted) {
                    AnimeWrappedSheet.show(rootCtx);
                  }
                },
              ),

              const SizedBox(height: 14),

              // 2. Metrics Strip
              Row(
                children: [
                  Expanded(
                    child: _metricBox(
                      context,
                      label: 'Days Active',
                      value: '${insights.daysActive}',
                      icon: Symbols.calendar_today,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricBox(
                      context,
                      label: 'Signals Logged',
                      value: '${insights.totalEvents}',
                      icon: Symbols.analytics,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _metricBox(
                      context,
                      label: 'Privacy State',
                      value: insights.analyticsEnabled ? 'Active' : 'Paused',
                      icon: insights.analyticsEnabled ? Symbols.check_circle : Symbols.pause_circle,
                      color: AppColors.adaptAccent(
                        context,
                        insights.analyticsEnabled ? Colors.green : Colors.orange,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // 3. Top Learned Genre Affinities
              Text(
                'Learned Genre Affinities',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              if (topGenres.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'No genre preferences learned yet. Add anime to your watchlist or rate titles to build your taste map.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...topGenres.take(5).map((g) {
                  final pct = (g.sharePercent).clamp(0.0, 100.0);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(g.name, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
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

              if (topIntents.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Top Search Interests',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: topIntents.map((intent) {
                    return Chip(
                      avatar: const Icon(Symbols.search, size: 14),
                      label: Text(intent),
                      visualDensity: VisualDensity.compact,
                    );
                  }).toList(),
                ),
              ],

              const SizedBox(height: 20),

              // 4. Privacy Controls & Clear History
              const Divider(height: 1, thickness: 0.5),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Clear Activity History',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.error,
                          ),
                        ),
                        Text(
                          'Permanently wipe all logged events and reset your learned taste profile.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AniButton.outline(
                    size: AniButtonSize.small,
                    customColor: colorScheme.error,
                    icon: Symbols.delete_forever,
                    label: 'Clear History',
                    onPressed: () async {
                      final confirmed = await AniDialog.confirm(
                        context: context,
                        icon: Symbols.delete_forever,
                        title: 'Clear Activity History',
                        message: 'Permanently remove all your behavioral events and reset your taste profile? This cannot be undone.',
                        confirmLabel: 'Clear All',
                        isDestructive: true,
                      );
                      if (!confirmed || !context.mounted) return;
                      final ok = await clearMyBehaviorHistory(ref);
                      if (!context.mounted) return;
                      if (ok) {
                        AniToast.success(context, 'Activity history wiped and taste reset.');
                        Navigator.of(context, rootNavigator: true).maybePop();
                      } else {
                        AniToast.error(context, 'Failed to clear activity history.');
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _metricBox(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
    Color? color,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color ?? cs.primary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
