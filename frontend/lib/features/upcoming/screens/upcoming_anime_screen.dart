import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/discover/widgets/hero_slideshow.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';
import 'package:anitrack/features/upcoming/providers/upcoming_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/minimalist_loading_screen.dart';

class UpcomingAnimeScreen extends ConsumerWidget {
  const UpcomingAnimeScreen({super.key});

  static IconData _resolveIcon(String iconName) {
    switch (iconName.toLowerCase()) {
      case 'calendar_month':
      case 'event':
        return Symbols.calendar_month;
      case 'video_settings':
      case 'construction':
        return Symbols.video_settings;
      case 'campaign':
      case 'announcement':
        return Symbols.campaign;
      case 'theaters':
      case 'movie':
        return Symbols.theaters;
      case 'trending_up':
      default:
        return Symbols.trending_up;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bundleAsync = ref.watch(upcomingBundleProvider);
    final activeFilter = ref.watch(selectedUpcomingFilterProvider);
    final screen = ScreenContext.of(context);
    final cardSpacing = screen.horizontalCardSpacing;
    final cardWidth = screen.horizontalCardWidth(spacing: cardSpacing);

    if (bundleAsync.isLoading && !bundleAsync.hasValue) {
      return const MinimalistLoadingScreen(
        message: 'Discovering upcoming anime & release dates...',
      );
    }

    if (bundleAsync.hasError && !bundleAsync.hasValue) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Upcoming Anime'),
        ),
        body: Center(
          child: ErrorStateWidget(
            message: 'Unable to load upcoming anime. Please check your connection.',
            onRetry: () => ref.refresh(upcomingBundleProvider),
          ),
        ),
      );
    }

    final bundle = bundleAsync.valueOrNull ??
        const UpcomingBundleModel(heroSlides: [], rails: [], totalUpcoming: 0);

    // Apply active category filter
    final displayedRails = bundle.rails.where((rail) {
      if (activeFilter == 'All') return true;
      if (activeFilter == 'Scheduled') return rail.id == 'scheduled_premieres';
      if (activeFilter == 'In Production') return rail.id == 'in_production';
      if (activeFilter == 'Just Announced') return rail.id == 'just_announced';
      if (activeFilter == 'Movies') return rail.id == 'upcoming_movies';
      return true;
    }).toList();

    final filterOptions = [
      {'label': 'All', 'icon': Symbols.grid_view},
      {'label': 'Scheduled', 'icon': Symbols.calendar_month},
      {'label': 'In Production', 'icon': Symbols.video_settings},
      {'label': 'Just Announced', 'icon': Symbols.campaign},
      {'label': 'Movies', 'icon': Symbols.theaters},
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Upcoming Anime'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Text(
                '${bundle.totalUpcoming} Titles',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Upcoming Releases',
            icon: const Icon(Symbols.refresh, size: 20),
            onPressed: () => ref.refresh(upcomingBundleProvider),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(upcomingBundleProvider);
          await ref.read(upcomingBundleProvider.future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            // Subtitle info banner
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
              child: Text(
                'Track scheduled release years, studio production progress, and newly announced projects.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ),

            // Hero Spotlight Slideshow (Top Anticipated)
            if (bundle.heroSlides.isNotEmpty && activeFilter == 'All') ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: HeroSlideshow(slides: bundle.heroSlides),
              ),
            ],

            // Filter Chips Bar
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 6),
              child: Row(
                children: filterOptions.map((opt) {
                  final label = opt['label'] as String;
                  final icon = opt['icon'] as IconData;
                  final isSelected = activeFilter == label;

                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AniFilterChip(
                      isSelected: isSelected,
                      label: label,
                      icon: icon,
                      onTap: () {
                        ref.read(selectedUpcomingFilterProvider.notifier).state = label;
                      },
                    ),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 12),

            // Rails
            if (displayedRails.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Symbols.search_off, size: 48, color: colorScheme.onSurfaceVariant),
                      const SizedBox(height: 12),
                      Text(
                        'No titles found for "$activeFilter"',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      AniButton.ghost(
                        label: 'View All Upcoming',
                        onPressed: () {
                          ref.read(selectedUpcomingFilterProvider.notifier).state = 'All';
                        },
                      ),
                    ],
                  ),
                ),
              )
            else
              ...displayedRails.map((rail) {
                return _buildUpcomingRail(
                  context: context,
                  rail: rail,
                  theme: theme,
                  colorScheme: colorScheme,
                  cardWidth: cardWidth,
                  cardSpacing: cardSpacing,
                );
              }),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildUpcomingRail({
    required BuildContext context,
    required UpcomingRailModel rail,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required double cardWidth,
    required double cardSpacing,
  }) {
    if (rail.items.isEmpty) return const SizedBox.shrink();

    final railIcon = _resolveIcon(rail.icon);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowHeight = AnimeCard.computeRailHeight(
      cardWidth: cardWidth,
      textScale: textScale,
      verticalPadding: 16.0,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(railIcon, size: 18, color: colorScheme.primary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              rail.title,
                              style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${rail.items.length}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (rail.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        rail.subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 10),

        // Horizontal Scrolling Rail
        SizedBox(
          height: rowHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 8),
            itemCount: rail.items.length,
            separatorBuilder: (context, index) => SizedBox(width: cardSpacing),
            itemBuilder: (context, index) {
              final anime = rail.items[index];
              return SizedBox(
                width: cardWidth,
                child: AnimeCard(
                  anime: anime,
                  onTap: () => context.push(AppRoutes.animeDetailRoute(anime.id)),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
}
