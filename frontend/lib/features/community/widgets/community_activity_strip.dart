import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class CommunityActivityDestination {
  final String id;
  final String label;
  final String route;
  final IconData icon;

  const CommunityActivityDestination({
    required this.id,
    required this.label,
    required this.route,
    required this.icon,
  });
}

/// Compact activity strip connecting Feed, Social, Tournaments, Tier Lists, and Watch Party.
class CommunityActivityStrip extends ConsumerWidget {
  final String activeId;
  final ValueChanged<String>? onSelectTab;

  const CommunityActivityStrip({
    super.key,
    required this.activeId,
    this.onSelectTab,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(featureFlagsProvider);
    if (!flags.isCommunityHubSubnavEnabled) return const SizedBox.shrink();

    final items = <CommunityActivityDestination>[
      if (flags.isFeedEnabled)
        const CommunityActivityDestination(
          id: 'feed',
          label: 'Feed & News',
          route: AppRoutes.feed,
          icon: Symbols.newspaper,
        ),
      if (flags.isSocialEnabled)
        const CommunityActivityDestination(
          id: 'social',
          label: 'Social Lounge',
          route: AppRoutes.social,
          icon: Symbols.forum,
        ),
      if (flags.isPageEnabled('tournaments'))
        const CommunityActivityDestination(
          id: 'tournaments',
          label: 'Tournaments',
          route: AppRoutes.tournaments,
          icon: Symbols.trophy,
        ),
      if (flags.isPageEnabled('tier_list'))
        const CommunityActivityDestination(
          id: 'tier_list',
          label: 'Tier Lists',
          route: AppRoutes.tierList,
          icon: Symbols.stacked_bar_chart,
        ),
      if (flags.isPageEnabled('watch_party'))
        const CommunityActivityDestination(
          id: 'watch_party',
          label: 'Watch Party',
          route: AppRoutes.watchParty,
          icon: Symbols.live_tv,
        ),
    ];

    if (items.length <= 1) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final item = items[index];
            final selected = item.id == activeId;
            return InkWell(
              borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
              onTap: () {
                if (selected) return;
                if (onSelectTab != null &&
                    (item.id == 'feed' || item.id == 'social')) {
                  onSelectTab!(item.id);
                  return;
                }
                context.go(item.route);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: selected
                      ? cs.primary.withValues(alpha: 0.14)
                      : cs.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                  border: Border.all(
                    color: selected
                        ? cs.primary.withValues(alpha: 0.45)
                        : cs.outlineVariant.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.icon,
                      size: 16,
                      fill: selected ? 1 : 0,
                      color: selected ? cs.primary : cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
