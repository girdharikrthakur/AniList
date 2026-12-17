import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/shell_top_bar_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/community/screens/feed_screen.dart';
import 'package:anitrack/features/community/screens/social_screen.dart';
import 'package:anitrack/features/community/widgets/community_filter_bar.dart';

/// Unified Community hub containing both **Feed** (official news/articles)
/// and **Social** (community discussions) inside a single tabbed view.
class CommunityHubScreen extends ConsumerStatefulWidget {
  final int? initialTabIndex;
  final String? initialHashtag;

  const CommunityHubScreen({
    super.key,
    this.initialTabIndex,
    this.initialHashtag,
  });

  @override
  ConsumerState<CommunityHubScreen> createState() => _CommunityHubScreenState();
}

class _CommunityHubScreenState extends ConsumerState<CommunityHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    final hasHashtag = (widget.initialHashtag ?? '').trim().isNotEmpty;
    final int rawInitial =
        widget.initialTabIndex ??
            (hasHashtag ? 1 : ref.read(communityActiveTabProvider));
    final int initial = rawInitial.clamp(0, 1);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: initial,
    );
    _tabController.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(communityActiveTabProvider) != _tabController.index) {
        ref.read(communityActiveTabProvider.notifier).state = _tabController.index;
      }
    });
  }

  @override
  void didUpdateWidget(covariant CommunityHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final req = widget.initialTabIndex ??
        ((widget.initialHashtag ?? '').trim().isNotEmpty &&
                widget.initialHashtag != oldWidget.initialHashtag
            ? 1
            : null);
    if (req != null &&
        req >= 0 &&
        req < _tabController.length &&
        _tabController.index != req) {
      _tabController.animateTo(req);
    }
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    if (ref.read(communityActiveTabProvider) != _tabController.index) {
      ref.read(communityActiveTabProvider.notifier).state = _tabController.index;
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final feedEnabled = flags.isFeedEnabled;
    final socialEnabled = flags.isSocialEnabled;

    ref.listen<int>(communityActiveTabProvider, (_, next) {
      if (feedEnabled &&
          socialEnabled &&
          next >= 0 &&
          next < _tabController.length &&
          _tabController.index != next) {
        _tabController.animateTo(next);
      }
    });

    final topClearance = AniShellTopBarScope.clearanceOf(context);

    if (!feedEnabled && socialEnabled) {
      return Scaffold(
        floatingActionButton: const CommunityCreatePostFab(isFeedTab: false),
        body: Padding(
          padding: EdgeInsets.only(top: topClearance),
          child: SocialScreen(
            embeddedInHub: true,
            initialHashtag: widget.initialHashtag,
          ),
        ),
      );
    }
    if (feedEnabled && !socialEnabled) {
      return Scaffold(
        floatingActionButton: const CommunityCreatePostFab(isFeedTab: true),
        body: Padding(
          padding: EdgeInsets.only(top: topClearance),
          child: const FeedScreen(embeddedInHub: true),
        ),
      );
    }

    final activeHubTab = ref.watch(communityActiveTabProvider);

    return Scaffold(
      floatingActionButton: CommunityCreatePostFab(isFeedTab: activeHubTab == 0),
      body: Column(
        children: [
          Container(
            key: const Key('community_hub_top_bar'),
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm + topClearance,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow.withValues(alpha: 0.92),
              border: Border(
                bottom: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.28),
                  width: 1,
                ),
              ),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Container(
                  key: const Key('community_hub_switch_container'),
                  height: 36,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHigh.withValues(alpha: 0.85),
                    borderRadius: AniSurfaceStyle.navBorderRadiusOf(context),
                    border: Border.all(
                      color: cs.outlineVariant.withValues(alpha: 0.34),
                      width: 1,
                    ),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    splashBorderRadius: BorderRadius.circular(
                      AniSurfaceStyle.innerRadius(
                        AniSurfaceStyle.navRadiusOf(context),
                        inset: 3,
                      ),
                    ),
                    indicator: BoxDecoration(
                      color: cs.primary,
                      borderRadius: BorderRadius.circular(
                        AniSurfaceStyle.innerRadius(
                          AniSurfaceStyle.navRadiusOf(context),
                          inset: 3,
                        ),
                      ),
                    ),
                    labelColor: cs.onPrimary,
                    unselectedLabelColor: cs.onSurfaceVariant,
                    labelStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    tabs: [
                      Tab(
                        key: const Key('community_hub_tab_feed'),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Symbols.newspaper, size: 17),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                l10n.navFeed,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Tab(
                        key: const Key('community_hub_tab_social'),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Symbols.forum, size: 17),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                l10n.navSocial,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                const FeedScreen(embeddedInHub: true),
                SocialScreen(
                  embeddedInHub: true,
                  initialHashtag: widget.initialHashtag,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
