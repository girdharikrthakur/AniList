import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/goblin_list/models/goblin_list_models.dart';
import 'package:anitrack/features/goblin_list/providers/goblin_list_provider.dart';
import 'package:anitrack/features/goblin_list/widgets/goblin_verdict_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/goblin_icons.dart';

enum _GoblinViewMode { grid, list }

class GoblinListScreen extends ConsumerStatefulWidget {
  const GoblinListScreen({super.key});

  @override
  ConsumerState<GoblinListScreen> createState() => _GoblinListScreenState();
}

class _GoblinListScreenState extends ConsumerState<GoblinListScreen>
    with SingleTickerProviderStateMixin {
  String? _selectedTabSlug;
  String? _selectedWeek;
  String? _selectedCategory;
  _GoblinViewMode _viewMode = _GoblinViewMode.grid;

  late final AnimationController _switchCtrl;
  late final Animation<double> _switchFade;

  static const _categories = <({String? key, String label, bool isGem})>[
    (key: null, label: 'All Drops', isGem: false),
    (key: 'weekly_pick', label: 'Weekly Picks', isGem: false),
    (key: 'hidden_gem', label: 'Hidden Gems', isGem: true),
    (key: 'binge_trap', label: 'Binge Traps', isGem: false),
    (key: 'chaos_pick', label: 'Midnight Chaos', isGem: true),
    (key: 'zero_filler', label: 'Zero Filler', isGem: false),
  ];

  @override
  void initState() {
    super.initState();
    _switchCtrl = AnimationController(
      vsync: this,
      duration: AppMotion.tabDuration,
      value: 1.0,
    );
    _switchFade = CurvedAnimation(
      parent: _switchCtrl,
      curve: AppMotion.enterCurve,
    );
  }

  @override
  void dispose() {
    _switchCtrl.dispose();
    super.dispose();
  }

  void _triggerContentTransition() {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _switchCtrl.value = 1.0;
      return;
    }
    _switchCtrl.forward(from: 0.0);
  }

  void _selectTab(String slug) {
    if (_selectedTabSlug == slug) return;
    setState(() {
      _selectedTabSlug = slug;
      _selectedCategory = null;
    });
    _triggerContentTransition();
  }

  void _selectViewMode(_GoblinViewMode mode) {
    if (_viewMode == mode) return;
    setState(() => _viewMode = mode);
    _triggerContentTransition();
  }

  void _selectCategory(String? key) {
    if (_selectedCategory == key) return;
    setState(() => _selectedCategory = key);
    _triggerContentTransition();
  }

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(featureFlagsProvider);
    final topClearance = AniShellTopBarScope.clearanceOf(context);
    final filter = GoblinListFilter(
      tab: _selectedTabSlug,
      week: flags.isGoblinListArchivesEnabled ? _selectedWeek : null,
      category: _selectedCategory,
    );
    final listAsync = ref.watch(goblinListProvider(filter));
    final cs = Theme.of(context).colorScheme;
    final emerald = AppColors.adaptAccent(context, const Color(0xFF10B981));
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(goblinListProvider(filter)),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
            ),
            child: listAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Padding(
                padding: EdgeInsets.only(top: topClearance + AppSpacing.xl),
                child: ErrorStateWidget(
                  title: 'Goblin List Unavailable',
                  message: 'Could not load curated recommendations right now.',
                  onRetry: () => ref.invalidate(goblinListProvider(filter)),
                ),
              ),
              data: (data) {
                final activeTabs = data.tabs
                    .where((t) => t.isActive)
                    .toList(growable: false);
                GoblinListTabModel? currentTab;
                if (activeTabs.isNotEmpty) {
                  final wantedSlug = _selectedTabSlug ?? data.activeTabSlug;
                  currentTab = activeTabs.firstWhere(
                    (t) => t.slug == wantedSlug,
                    orElse: () => activeTabs.first,
                  );
                }

                final heroSectionAllowed =
                    flags.isGoblinListHeroEnabled && data.sectionEnabled('hero');
                final showTabCustomHero = heroSectionAllowed &&
                    currentTab != null &&
                    currentTab.heroEnabled &&
                    currentTab.hasCustomHero &&
                    _selectedCategory == null;
                final showHero = !showTabCustomHero &&
                    heroSectionAllowed &&
                    (currentTab?.heroEnabled ?? true) &&
                    data.heroPick != null &&
                    _selectedCategory == null &&
                    (currentTab == null ||
                        currentTab.sections.any((s) => s.items.isNotEmpty));
                final showArchives = flags.isGoblinListArchivesEnabled &&
                    data.sectionEnabled('archives') &&
                    data.weeks.length > 1;
                final showWeekly = flags.isGoblinListWeeklyPicksEnabled &&
                    data.sectionEnabled('weekly_picks');
                final showGems = flags.isGoblinListHiddenGemsEnabled &&
                    data.sectionEnabled('hidden_gems');

                final usingTabs = currentTab != null;
                final dynamicSections = currentTab == null
                    ? const <GoblinListSectionModel>[]
                    : currentTab.sections
                        .where((s) => s.isActive)
                        .toList(growable: false);

                // Collect categories present in the active scope so filters never appear on empty tabs.
                final rawItemsInScope = usingTabs
                    ? [for (final s in dynamicSections) ...s.items]
                    : data.items;
                final presentCategoryKeys = rawItemsInScope
                    .where(
                      (e) => _entryMatchesFilter(
                        e,
                        selectedCategory: null,
                        showWeekly: showWeekly,
                        showGems: showGems,
                      ),
                    )
                    .map((e) => e.category)
                    .toSet();

                final visibleCategoryChips = presentCategoryKeys.length >= 2 || _selectedCategory != null
                    ? _categories.where((c) {
                        if (c.key == null) return showWeekly || showGems;
                        return presentCategoryKeys.contains(c.key) ||
                            c.key == _selectedCategory;
                      }).toList(growable: false)
                    : const <({String? key, String label, bool isGem})>[];

                final visibleDynamicSections = usingTabs
                    ? dynamicSections
                        .map(
                          (sec) => (
                            section: sec,
                            items: sec.items
                                .where(
                                  (e) => _entryMatchesFilter(
                                    e,
                                    selectedCategory: _selectedCategory,
                                    showWeekly: showWeekly,
                                    showGems: showGems,
                                  ),
                                )
                                .toList(growable: false),
                          ),
                        )
                        .where((pair) => pair.items.isNotEmpty)
                        .toList(growable: false)
                    : const <({GoblinListSectionModel section, List<GoblinListEntryModel> items})>[];

                final totalVisibleCount = usingTabs
                    ? visibleDynamicSections.fold<int>(
                        0,
                        (sum, pair) => sum + pair.items.length,
                      )
                    : data.items.length;
                final listEmpty = totalVisibleCount == 0;
                final allSectionsDisabled =
                    !showWeekly && !showGems && !showHero && !showTabCustomHero;

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final availableWidth = math.min(
                      constraints.maxWidth,
                      AniSurfaceStyle.maxContentWidthOf(context),
                    );
                    final gridLayout = AnimeGridDelegate.computeLayout(
                      context: context,
                      maxWidth: availableWidth,
                    );
                    final gridDelegate =
                        SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: gridLayout.crossAxisCount,
                      crossAxisSpacing: gridLayout.crossAxisSpacing,
                      mainAxisSpacing: gridLayout.mainAxisSpacing,
                      mainAxisExtent: AnimeCard.computeHeight(
                        cardWidth: gridLayout.cardWidth,
                        textScale: textScale,
                      ),
                    );

                    void inspectEntry(GoblinListEntryModel entry) =>
                        showGoblinVerdictSheet(context, ref, entry);
                    void openDetail(GoblinListEntryModel entry) =>
                        GuardedNavigation.openAnimeDetail(
                          context,
                          ref,
                          animeId: entry.animeId,
                        );

                    return CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            context.aniSpacing.pagePadH,
                            topClearance + context.aniSpacing.md,
                            context.aniSpacing.pagePadH,
                            0,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _IssueHeaderBar(
                                  selectedWeek: data.selectedWeek,
                                  weeks: showArchives ? data.weeks : const [],
                                  emerald: emerald,
                                  onSelectWeek: (w) {
                                    setState(() => _selectedWeek = w);
                                    _triggerContentTransition();
                                  },
                                  onRefresh: () =>
                                      ref.invalidate(goblinListProvider(filter)),
                                ),
                                SizedBox(height: context.aniSpacing.md),
                                if (activeTabs.isNotEmpty) ...[
                                  _GoblinTabBarStrip(
                                    tabs: activeTabs,
                                    selectedSlug: currentTab!.slug,
                                    emerald: emerald,
                                    onSelectTab: _selectTab,
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                ],
                                AniContentSwitcher(
                                  duration: AppMotion.tabDuration,
                                  child: showTabCustomHero && currentTab != null
                                      ? () {
                                          final tabHeroAnimeId = currentTab!.heroAnimeId;
                                          return Padding(
                                            key: ValueKey(
                                              'hero-tab-${currentTab.slug}',
                                            ),
                                            padding: const EdgeInsets.only(
                                              bottom: AppSpacing.md,
                                            ),
                                            child: _TabHeroSpotlightCard(
                                              tab: currentTab,
                                              emerald: emerald,
                                              onOpenDetail: tabHeroAnimeId != null
                                                  ? () => GuardedNavigation.openAnimeDetail(
                                                        context,
                                                        ref,
                                                        animeId: tabHeroAnimeId,
                                                      )
                                                  : null,
                                            ),
                                          );
                                        }()
                                      : (showHero
                                          ? Padding(
                                              key: ValueKey(
                                                'hero-pick-${data.heroPick!.id}',
                                              ),
                                              padding: const EdgeInsets.only(
                                                bottom: AppSpacing.md,
                                              ),
                                              child: _HeroSpotlightCard(
                                                entry: data.heroPick!,
                                                emerald: emerald,
                                                onInspect: () =>
                                                    inspectEntry(data.heroPick!),
                                                onOpenDetail: () =>
                                                    openDetail(data.heroPick!),
                                              ),
                                            )
                                          : const SizedBox.shrink(
                                              key: ValueKey('hero-none'),
                                            )),
                                ),
                                if (!allSectionsDisabled &&
                                    (!listEmpty || visibleCategoryChips.isNotEmpty)) ...[
                                  _GoblinViewFilterToolbar(
                                    chips: visibleCategoryChips,
                                    selectedCategory: _selectedCategory,
                                    totalCount: totalVisibleCount,
                                    viewMode: _viewMode,
                                    emerald: emerald,
                                    onSelectCategory: _selectCategory,
                                    onSelectViewMode: _selectViewMode,
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (allSectionsDisabled)
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: GlassContainer(
                                enableBlur: false,
                                padding: const EdgeInsets.all(AppSpacing.xl),
                                child: EmptyStateWidget(
                                  icon: Symbols.visibility_off,
                                  title: 'Sections Hidden',
                                  message:
                                      'An administrator has temporarily disabled all Goblin List shelves.',
                                  action: AniButton.tonal(
                                    icon: Symbols.refresh,
                                    label: 'Refresh',
                                    onPressed: () =>
                                        ref.invalidate(goblinListProvider(filter)),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else if (listEmpty)
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            sliver: SliverFadeTransition(
                              opacity: _switchFade,
                              sliver: SliverToBoxAdapter(
                                child: GlassContainer(
                                  enableBlur: false,
                                  padding: const EdgeInsets.all(AppSpacing.xl),
                                  child: EmptyStateWidget(
                                    icon: Symbols.inventory_2,
                                    title: currentTab != null
                                        ? 'No Picks in ${currentTab.title} Yet'
                                        : 'No Goblin Drops Yet',
                                    message: _selectedCategory != null
                                        ? 'No anime match this filter for the selected edition.'
                                        : (currentTab != null
                                            ? 'Add sections and anime drops inside Web Admin Goblin Studio for this tab.'
                                            : 'Admins can publish weekly picks or auto-curate from the Web Admin Goblin Studio.'),
                                    action: _selectedCategory != null
                                        ? AniButton.tonal(
                                            label: 'Clear Filter',
                                            onPressed: () =>
                                                _selectCategory(null),
                                          )
                                        : AniButton.tonal(
                                            icon: Symbols.refresh,
                                            label: 'Check Again',
                                            onPressed: () => ref.invalidate(
                                              goblinListProvider(filter),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else if (usingTabs)
                          for (final pair in visibleDynamicSections)
                            ..._buildSectionSlivers(
                              context,
                              title: pair.section.title,
                              subtitle: pair.section.subtitle,
                              layoutStyle: pair.section.layoutStyle,
                              items: pair.items,
                              viewMode: _viewMode,
                              availableWidth: availableWidth,
                              gridDelegate: gridDelegate,
                              cardWidth: gridLayout.cardWidth,
                              textScale: textScale,
                              emerald: emerald,
                              fadeAnimation: _switchFade,
                              onInspect: inspectEntry,
                              onOpenDetail: openDetail,
                            )
                        else
                          ..._buildSectionSlivers(
                            context,
                            title: null,
                            subtitle: null,
                            layoutStyle: 'grid',
                            items: data.items,
                            viewMode: _viewMode,
                            availableWidth: availableWidth,
                            gridDelegate: gridDelegate,
                            cardWidth: gridLayout.cardWidth,
                            textScale: textScale,
                            emerald: emerald,
                            fadeAnimation: _switchFade,
                            onInspect: inspectEntry,
                            onOpenDetail: openDetail,
                          ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.xl,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Center(
                              child: Text(
                                'Curated exclusively by ani-admins.',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSectionSlivers(
    BuildContext context, {
    required String? title,
    required String? subtitle,
    required String layoutStyle,
    required List<GoblinListEntryModel> items,
    required _GoblinViewMode viewMode,
    required double availableWidth,
    required SliverGridDelegateWithFixedCrossAxisCount gridDelegate,
    required double cardWidth,
    required double textScale,
    required Color emerald,
    required Animation<double> fadeAnimation,
    required ValueChanged<GoblinListEntryModel> onInspect,
    required ValueChanged<GoblinListEntryModel> onOpenDetail,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final useHorizontalRail =
        viewMode == _GoblinViewMode.grid &&
        layoutStyle == 'rail' &&
        availableWidth >= 680;
    final showList = viewMode == _GoblinViewMode.list;
    final gridPadH = availableWidth < AppBreakpoints.mobile ? 8.0 : AppSpacing.lg;

    return [
      if (title != null)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            gridPadH,
            0,
            gridPadH,
            AppSpacing.sm,
          ),
          sliver: SliverFadeTransition(
            opacity: fadeAnimation,
            sliver: SliverToBoxAdapter(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (subtitle != null && subtitle.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _NumericPill(
                    label: showList
                        ? 'LIST'
                        : layoutStyle.toUpperCase(),
                    value: '${items.length}',
                    color: emerald,
                  ),
                ],
              ),
            ),
          ),
        ),
      if (useHorizontalRail)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          sliver: SliverFadeTransition(
            opacity: fadeAnimation,
            sliver: SliverToBoxAdapter(
              child: SizedBox(
                height: AnimeCard.computeRailHeight(
                  cardWidth: 176,
                  textScale: textScale,
                  verticalPadding: 14,
                ),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final entry = items[index];
                    return RepaintBoundary(
                      child: SizedBox(
                        width: 176,
                        child: AnimeCard(
                          anime: entry.toAnimeModel(),
                          cardWidth: 176,
                          onTap: () => onInspect(entry),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        )
      else if (showList)
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            gridPadH,
            0,
            gridPadH,
            AppSpacing.lg,
          ),
          sliver: SliverFadeTransition(
            opacity: fadeAnimation,
            sliver: SliverList.separated(
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final entry = items[index];
                return RepaintBoundary(
                  child: _GoblinListCompactRow(
                    rank: index + 1,
                    entry: entry,
                    emerald: emerald,
                    onInspect: () => onInspect(entry),
                    onOpenDetail: () => onOpenDetail(entry),
                  ),
                );
              },
            ),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            gridPadH,
            0,
            gridPadH,
            AppSpacing.lg,
          ),
          sliver: SliverFadeTransition(
            opacity: fadeAnimation,
            sliver: SliverGrid.builder(
              itemCount: items.length,
              gridDelegate: gridDelegate,
              itemBuilder: (context, index) {
                final entry = items[index];
                return RepaintBoundary(
                  child: AnimeCard(
                    anime: entry.toAnimeModel(),
                    cardWidth: cardWidth,
                    onTap: () => onInspect(entry),
                  ),
                );
              },
            ),
          ),
        ),
    ];
  }
}

class _GoblinListCompactRow extends StatelessWidget {
  final int rank;
  final GoblinListEntryModel entry;
  final Color emerald;
  final VoidCallback onInspect;
  final VoidCallback onOpenDetail;

  const _GoblinListCompactRow({
    required this.rank,
    required this.entry,
    required this.emerald,
    required this.onInspect,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final amber = AppColors.adaptAccent(context, const Color(0xFFF59E0B));
    final rankText = '#${rank.toString().padLeft(2, '0')}';

    return AnimeCardCompact(
      anime: entry.toAnimeModel(),
      showProgress: false,
      statusLabel: '$rankText · ${entry.categoryLabel}',
      statusColor: emerald,
      summaryText: entry.goblinVerdict,
      onTap: onInspect,
      footerWidget: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.xs,
          runSpacing: 6,
          children: [
            _NumericPill(
              label: 'CHAOS',
              value: '${entry.chaosScore}',
              color: amber,
            ),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                InkWell(
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  onTap: onInspect,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      'Read Verdict',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: emerald,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  onTap: onOpenDetail,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Open',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: cs.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(Symbols.arrow_forward, size: 13, color: cs.primary),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _IssueHeaderBar extends StatelessWidget {
  final String? selectedWeek;
  final List<String> weeks;
  final Color emerald;
  final ValueChanged<String> onSelectWeek;
  final VoidCallback onRefresh;

  const _IssueHeaderBar({
    required this.selectedWeek,
    required this.weeks,
    required this.emerald,
    required this.onSelectWeek,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 660;
        final titleCluster = Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: emerald.withValues(alpha: 0.14),
                borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                  context,
                  compact: true,
                ),
                border: Border.all(color: emerald.withValues(alpha: 0.35)),
              ),
              child: Center(child: GoblinCrestIcon(size: 20, color: emerald)),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selectedWeek != null
                        ? 'GOBLIN DROP // $selectedWeek'
                        : context.l10n.goblinListHeaderTag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: emerald,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  Text(
                    context.l10n.goblinListSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );

        final editionChips = weeks.length > 1
            ? Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'EDITIONS:',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final week in weeks)
                    AniFilterChip(
                      label: week,
                      isSelected: week == selectedWeek,
                      height: 26,
                      onTap: () => onSelectWeek(week),
                    ),
                ],
              )
            : null;

        final refreshBtn = IconButton(
          tooltip: 'Refresh Goblin List',
          onPressed: onRefresh,
          icon: const Icon(Symbols.refresh, size: 20),
        );

        if (isWide) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: titleCluster),
              const SizedBox(width: AppSpacing.md),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (editionChips != null) ...[
                    editionChips,
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  refreshBtn,
                ],
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: titleCluster),
                refreshBtn,
              ],
            ),
            if (editionChips != null) ...[
              const SizedBox(height: AppSpacing.sm),
              editionChips,
            ],
          ],
        );
      },
    );
  }
}

/// True horizontal underline tab strip synced with Web Admin Goblin Studio tabs.
class _GoblinTabBarStrip extends StatelessWidget {
  final List<GoblinListTabModel> tabs;
  final String selectedSlug;
  final Color emerald;
  final ValueChanged<String> onSelectTab;

  const _GoblinTabBarStrip({
    required this.tabs,
    required this.selectedSlug,
    required this.emerald,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canStretchEvenly =
              tabs.length <= 4 && constraints.maxWidth >= tabs.length * 136;
          if (canStretchEvenly) {
            return Row(
              children: [
                for (final tab in tabs)
                  Expanded(
                    child: _GoblinUnderlineTabCell(
                      tab: tab,
                      selected: tab.slug == selectedSlug,
                      emerald: emerald,
                      stretch: true,
                      onTap: () => onSelectTab(tab.slug),
                    ),
                  ),
              ],
            );
          }

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final tab in tabs)
                  _GoblinUnderlineTabCell(
                    tab: tab,
                    selected: tab.slug == selectedSlug,
                    emerald: emerald,
                    stretch: false,
                    onTap: () => onSelectTab(tab.slug),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GoblinUnderlineTabCell extends StatelessWidget {
  final GoblinListTabModel tab;
  final bool selected;
  final Color emerald;
  final bool stretch;
  final VoidCallback onTap;

  const _GoblinUnderlineTabCell({
    required this.tab,
    required this.selected,
    required this.emerald,
    required this.stretch,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = selected ? emerald : cs.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: stretch ? MainAxisSize.max : MainAxisSize.min,
              children: [
                GoblinTabIcon(
                  iconKey: tab.iconKey,
                  size: 16,
                  color: fg,
                ),
                const SizedBox(width: 8),
                if (stretch)
                  Flexible(
                    child: Text(
                      tab.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? cs.onSurface : cs.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      tab.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? cs.onSurface : cs.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 0,
            child: AnimatedContainer(
              duration: AppMotion.tabDuration,
              curve: AppMotion.enterCurve,
              height: 2.5,
              decoration: BoxDecoration(
                color: selected ? emerald : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GoblinViewFilterToolbar extends StatelessWidget {
  final List<({String? key, String label, bool isGem})> chips;
  final String? selectedCategory;
  final int totalCount;
  final _GoblinViewMode viewMode;
  final Color emerald;
  final ValueChanged<String?> onSelectCategory;
  final ValueChanged<_GoblinViewMode> onSelectViewMode;

  const _GoblinViewFilterToolbar({
    required this.chips,
    required this.selectedCategory,
    required this.totalCount,
    required this.viewMode,
    required this.emerald,
    required this.onSelectCategory,
    required this.onSelectViewMode,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final leftControl = chips.isNotEmpty
        ? SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (var i = 0; i < chips.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  AniFilterChip(
                    label: chips[i].label,
                    isSelected: selectedCategory == chips[i].key,
                    height: 28,
                    onTap: () => onSelectCategory(chips[i].key),
                  ),
                ],
              ],
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _NumericPill(
                label: 'DROPS',
                value: '$totalCount',
                color: emerald,
              ),
            ],
          );

    final viewToggle = Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
          context,
          compact: true,
        ),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.26)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ViewModeBtn(
            icon: Symbols.grid_view,
            tooltip: context.l10n.goblinViewGrid,
            selected: viewMode == _GoblinViewMode.grid,
            emerald: emerald,
            onTap: () => onSelectViewMode(_GoblinViewMode.grid),
          ),
          _ViewModeBtn(
            icon: Symbols.view_list,
            tooltip: context.l10n.goblinViewList,
            selected: viewMode == _GoblinViewMode.list,
            emerald: emerald,
            onTap: () => onSelectViewMode(_GoblinViewMode.list),
          ),
        ],
      ),
    );

    return GlassContainer(
      enableBlur: false,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(child: leftControl),
          const SizedBox(width: AppSpacing.sm),
          if (chips.isNotEmpty) ...[
            _NumericPill(
              label: 'DROPS',
              value: '$totalCount',
              color: emerald,
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          viewToggle,
        ],
      ),
    );
  }
}

class _ViewModeBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final Color emerald;
  final VoidCallback onTap;

  const _ViewModeBtn({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.emerald,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.selectionDuration,
          curve: AppMotion.enterCurve,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: selected
                ? emerald.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
          ),
          child: Icon(
            icon,
            size: 17,
            color: selected ? emerald : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _HeroSpotlightCard extends StatelessWidget {
  final GoblinListEntryModel entry;
  final Color emerald;
  final VoidCallback onInspect;
  final VoidCallback onOpenDetail;

  const _HeroSpotlightCard({
    required this.entry,
    required this.emerald,
    required this.onInspect,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final amber = AppColors.adaptAccent(context, const Color(0xFFF59E0B));
    final imageUrl =
        (entry.animeBanner != null && entry.animeBanner!.isNotEmpty)
            ? entry.animeBanner!
            : (entry.animeCover ?? '');

    return GlassContainer(
      enableBlur: false,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          final visual = SizedBox(
            height: isWide ? 248 : 178,
            width: isWide ? constraints.maxWidth * 0.54 : double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (imageUrl.isNotEmpty)
                  AniNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 720,
                  )
                else
                  Container(color: cs.surfaceContainerHighest),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xDD0B0C10), Color(0x220B0C10)],
                    ),
                  ),
                ),
                Positioned(
                  left: AppSpacing.md,
                  top: AppSpacing.md,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC0B0C10),
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      border: Border.all(color: emerald.withValues(alpha: 0.65)),
                    ),
                    child: Text(
                      entry.customBadge?.isNotEmpty == true
                          ? entry.customBadge!
                          : "CHIEF'S PICK OF THE WEEK",
                      style: TextStyle(
                        color: emerald,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

          final copy = Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            _NumericPill(
                              label: 'CHAOS',
                              value: '${entry.chaosScore}',
                              color: amber,
                            ),
                            if (entry.animeScore != null)
                              _NumericPill(
                                label: 'SCORE',
                                value: entry.animeScore!.toStringAsFixed(1),
                                color: cs.primary,
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      entry.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '"${entry.goblinVerdict}"',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    AniButton.primary(
                      size: AniButtonSize.small,
                      icon: Symbols.arrow_forward,
                      label: 'Open Anime',
                      onPressed: onOpenDetail,
                    ),
                    AniButton.outline(
                      size: AniButtonSize.small,
                      icon: Symbols.menu_book,
                      label: 'Read Verdict',
                      onPressed: onInspect,
                    ),
                  ],
                ),
              ],
            ),
          );

          if (isWide) {
            return SizedBox(
              height: 248,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  visual,
                  Expanded(child: copy),
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [visual, copy],
          );
        },
      ),
    );
  }
}

class _TabHeroSpotlightCard extends StatelessWidget {
  final GoblinListTabModel tab;
  final Color emerald;
  final VoidCallback? onOpenDetail;

  const _TabHeroSpotlightCard({
    required this.tab,
    required this.emerald,
    this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final imageUrl = (tab.resolvedHeroImage ?? '').trim();
    final headline = (tab.heroTitle?.trim().isNotEmpty ?? false)
        ? tab.heroTitle!.trim()
        : (tab.heroAnimeTitle?.trim().isNotEmpty ?? false)
            ? tab.heroAnimeTitle!.trim()
            : tab.title;
    final badgeText = (tab.heroBadge?.trim().isNotEmpty ?? false)
        ? tab.heroBadge!.trim().toUpperCase()
        : '${tab.title.toUpperCase()} SPOTLIGHT';
    final subtitle = tab.heroSubtitle?.trim() ?? '';
    final ctaLabel = (tab.heroCtaLabel?.trim().isNotEmpty ?? false)
        ? tab.heroCtaLabel!.trim()
        : 'Open Anime';

    return GlassContainer(
      enableBlur: false,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          final visual = SizedBox(
            height: isWide ? 240 : 176,
            width: isWide ? constraints.maxWidth * 0.52 : double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (imageUrl.isNotEmpty)
                  AniNetworkImage(
                    imageUrl: imageUrl,
                    fit: BoxFit.cover,
                    memCacheWidth: 720,
                  )
                else
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          emerald.withValues(alpha: 0.22),
                          cs.surfaceContainerHighest,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Center(
                      child: GoblinTabIcon(
                        iconKey: tab.iconKey,
                        size: 46,
                        color: emerald.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x22000000), Color(0xBB0B0C10)],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  top: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC0B0C10),
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      border: Border.all(color: emerald.withValues(alpha: 0.65)),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        color: emerald,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );

          final copy = Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (tab.heroAnimeScore != null)
                          _NumericPill(
                            label: 'SCORE',
                            value: tab.heroAnimeScore!.toStringAsFixed(1),
                            color: emerald,
                          ),
                        if (tab.heroAnimeEpisodes != null)
                          _NumericPill(
                            label: 'EPS',
                            value: '${tab.heroAnimeEpisodes}',
                            color: cs.secondary,
                          ),
                      ],
                    ),
                    if (onOpenDetail != null)
                      AniButton.primary(
                        size: AniButtonSize.small,
                        icon: Symbols.arrow_forward,
                        label: ctaLabel,
                        onPressed: onOpenDetail,
                      ),
                  ],
                ),
              ],
            ),
          );

          if (isWide) {
            return SizedBox(
              height: 240,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [visual, Expanded(child: copy)],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [visual, copy],
          );
        },
      ),
    );
  }
}

class _NumericPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _NumericPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        '$label $value',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

bool _entryMatchesFilter(
  GoblinListEntryModel entry, {
  required String? selectedCategory,
  required bool showWeekly,
  required bool showGems,
}) {
  final isGem = entry.category == 'hidden_gem' || entry.category == 'chaos_pick';
  if (isGem && !showGems) return false;
  if (!isGem && !showWeekly) return false;
  if (selectedCategory != null && entry.category != selectedCategory) {
    return false;
  }
  return true;
}
