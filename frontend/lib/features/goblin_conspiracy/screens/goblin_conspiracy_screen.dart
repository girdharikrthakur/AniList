import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/features/goblin_conspiracy/models/goblin_conspiracy_models.dart';
import 'package:anitrack/features/goblin_conspiracy/providers/goblin_conspiracy_provider.dart';
import 'package:anitrack/features/goblin_conspiracy/widgets/goblin_memo_card.dart';
import 'package:anitrack/features/goblin_conspiracy/widgets/red_yarn_board.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/goblin_icons.dart';

class GoblinConspiracyScreen extends ConsumerStatefulWidget {
  const GoblinConspiracyScreen({super.key});

  @override
  ConsumerState<GoblinConspiracyScreen> createState() =>
      _GoblinConspiracyScreenState();
}

class _GoblinConspiracyScreenState
    extends ConsumerState<GoblinConspiracyScreen> {
  int _activeTab = 0; // 0 = Mystery Board, 1 = Goblin Gossip
  int? _selectedCaseId;

  static String _friendlyDifficulty(String raw) => switch (raw.toLowerCase()) {
        'recruit' => 'EASY',
        'agent' => 'CLEVER',
        'mastermind' => 'TRICKY',
        _ => raw.toUpperCase(),
      };

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(featureFlagsProvider);
    final topClearance = AniShellTopBarScope.clearanceOf(context);
    final dataAsync = ref.watch(goblinConspiracyProvider);
    final amber = AppColors.adaptAccent(context, const Color(0xFFF59E0B));
    final crimson = AppColors.adaptAccent(context, const Color(0xFFEF4444));
    final emerald = AppColors.adaptAccent(context, const Color(0xFF10B981));
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(goblinConspiracyProvider),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: dataAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Padding(
                padding: EdgeInsets.only(top: topClearance + AppSpacing.xl),
                child: ErrorStateWidget(
                  title: context.l10n.goblinMysteryOffline,
                  message: context.l10n.goblinMysteryOfflineSub,
                  onRetry: () => ref.invalidate(goblinConspiracyProvider),
                ),
              ),
              data: (data) {
                final gameEnabled = flags.isGoblinConspiracyGameEnabled &&
                    data.sectionEnabled('game');
                final dailyEnabled = flags.isGoblinConspiracyDailyEnabled &&
                    data.sectionEnabled('daily_challenge') &&
                    gameEnabled;
                final storiesEnabled = flags.isGoblinConspiracyStoriesEnabled &&
                    data.sectionEnabled('stories');
                final reactionsEnabled =
                    flags.isGoblinConspiracyReactionsEnabled &&
                        data.sectionEnabled('reactions') &&
                        storiesEnabled;

                final effectiveTab = (!gameEnabled && storiesEnabled)
                    ? 1
                    : ((gameEnabled && !storiesEnabled) ? 0 : _activeTab);

                GoblinConspiracyCaseModel? activeCase;
                int? nextCaseId;
                if (gameEnabled && data.cases.isNotEmpty) {
                  activeCase = data.cases.firstWhere(
                    (c) => c.id == _selectedCaseId,
                    orElse: () => data.dailyCase ?? data.cases.first,
                  );
                  if (data.cases.length > 1) {
                    final activeIdx =
                        data.cases.indexWhere((c) => c.id == activeCase!.id);
                    if (activeIdx >= 0) {
                      nextCaseId =
                          data.cases[(activeIdx + 1) % data.cases.length].id;
                    }
                  }
                }

                return CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        topClearance + AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.xl,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Compact Aligned Header
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: crimson.withValues(alpha: 0.14),
                                          borderRadius:
                                              AniSurfaceStyle.buttonBorderRadiusOf(
                                            context,
                                            compact: true,
                                          ),
                                          border: Border.all(
                                            color: crimson.withValues(alpha: 0.4),
                                          ),
                                        ),
                                        child: Center(
                                          child: GoblinConspiracyIcon(
                                            size: 20,
                                            color: crimson,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              context.l10n.goblinConspiracyBadge,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                color: crimson,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.0,
                                              ),
                                            ),
                                            Text(
                                              context.l10n.goblinConspiracyTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleLarge
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Refresh Mystery Files',
                                  onPressed: () =>
                                      ref.invalidate(goblinConspiracyProvider),
                                  icon: const Icon(Symbols.refresh, size: 20),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),

                            if (!gameEnabled && !storiesEnabled)
                              GlassContainer(
                                enableBlur: false,
                                padding: const EdgeInsets.all(AppSpacing.xl),
                                child: const EmptyStateWidget(
                                  icon: Symbols.visibility_off,
                                  title: 'Mystery Club Resting',
                                  message:
                                      'An administrator has temporarily hidden the puzzle game and goblin stories.',
                                ),
                              )
                            else ...[
                              // Underline Tab Header + Stats Telemetry Cluster (spaceBetween)
                              _ConspiracyCommandBar(
                                gameEnabled: gameEnabled,
                                storiesEnabled: storiesEnabled,
                                effectiveTab: effectiveTab,
                                caseCount: data.cases.length,
                                storyCount: data.stories.length,
                                solvedCount: data.personalStats.casesSolved,
                                bestScore: data.personalStats.totalBestScore,
                                maxCombo: data.personalStats.highestCombo,
                                crimson: crimson,
                                emerald: emerald,
                                amber: amber,
                                primary: cs.primary,
                                onSelectTab: (idx) {
                                  if (_activeTab != idx) {
                                    setState(() => _activeTab = idx);
                                  }
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Animated Tab Switch between Mystery Board and Goblin Gossip
                              AniContentSwitcher(
                                duration: AppMotion.tabDuration,
                                animateSize: false,
                                child: effectiveTab == 0 && gameEnabled
                                    ? Column(
                                        key: const ValueKey(
                                          'conspiracy-tab-board',
                                        ),
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          if (dailyEnabled &&
                                              data.dailyCase != null) ...[
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: AppSpacing.md,
                                                vertical: AppSpacing.sm,
                                              ),
                                              decoration: BoxDecoration(
                                                color: amber.withValues(
                                                  alpha: 0.12,
                                                ),
                                                borderRadius: AniSurfaceStyle
                                                    .panelBorderRadiusOf(
                                                  context,
                                                ),
                                                border: Border.all(
                                                  color: amber.withValues(
                                                    alpha: 0.35,
                                                  ),
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Expanded(
                                                    child: Row(
                                                      children: [
                                                        Icon(
                                                          Symbols.bolt,
                                                          size: 18,
                                                          color: amber,
                                                        ),
                                                        const SizedBox(
                                                          width: AppSpacing.xs,
                                                        ),
                                                        Expanded(
                                                          child: Text(
                                                            "Today's Mystery: ${data.dailyCase!.title} (${data.dailyCase!.isSolved ? "Solved" : "Ready!"})",
                                                            maxLines: 1,
                                                            overflow: TextOverflow
                                                                .ellipsis,
                                                            style: theme
                                                                .textTheme
                                                                .labelMedium
                                                                ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  if (activeCase?.id !=
                                                      data.dailyCase!.id)
                                                    TextButton(
                                                      onPressed: () => setState(
                                                        () => _selectedCaseId =
                                                            data.dailyCase!.id,
                                                      ),
                                                      child: const Text(
                                                        'Play Daily',
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(
                                              height: AppSpacing.sm,
                                            ),
                                          ],
                                          if (data.cases.isEmpty)
                                            GlassContainer(
                                              enableBlur: false,
                                              padding: const EdgeInsets.all(
                                                AppSpacing.xl,
                                              ),
                                              child: const EmptyStateWidget(
                                                icon: Symbols.grid_view,
                                                title: 'No Mysteries Ready Yet',
                                                message:
                                                    'Admins can create fun Goblin Clues puzzles or restore starter mysteries in Goblin Studio.',
                                              ),
                                            )
                                          else ...[
                                            _CaseDeckGrid(
                                              cases: data.cases,
                                              activeCaseId: activeCase!.id,
                                              crimson: crimson,
                                              emerald: emerald,
                                              amber: amber,
                                              difficultyLabeler:
                                                  _friendlyDifficulty,
                                              onSelectCase: (id) {
                                                if (_selectedCaseId != id) {
                                                  setState(
                                                    () => _selectedCaseId = id,
                                                  );
                                                }
                                              },
                                            ),
                                            const SizedBox(
                                              height: AppSpacing.md,
                                            ),
                                            // Animated Switcher when switching between Mystery Games
                                            AniContentSwitcher(
                                              duration: AppMotion.tabDuration,
                                              animateSize: false,
                                              child: RepaintBoundary(
                                                key: ValueKey(
                                                  'mystery-${activeCase.id}',
                                                ),
                                                child: RedYarnBoard(
                                                  caseModel: activeCase,
                                                  hasNextCase:
                                                      nextCaseId != null,
                                                  onNextCase: nextCaseId == null
                                                      ? null
                                                      : () => setState(
                                                            () =>
                                                                _selectedCaseId =
                                                                    nextCaseId,
                                                          ),
                                                  onSolved: ({
                                                    required int score,
                                                    required int elapsedSeconds,
                                                    required int maxCombo,
                                                  }) async {
                                                    final res = await ref
                                                        .read(
                                                          goblinConspiracyActionsProvider,
                                                        )
                                                        .submitScore(
                                                          caseId: activeCase!.id,
                                                          score: score,
                                                          elapsedSeconds:
                                                              elapsedSeconds,
                                                          maxCombo: maxCombo,
                                                        );
                                                    if (!context.mounted) {
                                                      return res;
                                                    }
                                                    if (res.ok) {
                                                      InAppNotification.success(
                                                        context,
                                                        res.isNewBest
                                                            ? 'Mystery Solved! New best score: ${res.bestScore}'
                                                            : 'Mystery Solved! Score: $score',
                                                      );
                                                    } else if (res.error !=
                                                        null) {
                                                      InAppNotification.warning(
                                                        context,
                                                        res.error!,
                                                      );
                                                    }
                                                    return res;
                                                  },
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      )
                                    : (effectiveTab == 1 && storiesEnabled
                                        ? _buildGossipSection(
                                            context,
                                            stories: data.stories,
                                            reactionsEnabled: reactionsEnabled,
                                          )
                                        : const SizedBox.shrink(
                                            key: ValueKey('conspiracy-tab-none'),
                                          )),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGossipSection(
    BuildContext context, {
    required List<GoblinConspiracyStoryModel> stories,
    required bool reactionsEnabled,
  }) {
    if (stories.isEmpty) {
      return GlassContainer(
        key: const ValueKey('conspiracy-tab-stories-empty'),
        enableBlur: false,
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: const EmptyStateWidget(
          icon: Symbols.description,
          title: 'No Goblin Gossip Yet',
          message:
              'Admins can publish funny Goblin stories and leaks inside Web Admin Goblin Studio.',
        ),
      );
    }

    return LayoutBuilder(
      key: const ValueKey('conspiracy-tab-stories'),
      builder: (context, constraints) {
        if (constraints.maxWidth >= 780) {
          final rows = <Widget>[];
          for (var i = 0; i < stories.length; i += 2) {
            final left = RepaintBoundary(
              child: _memoCard(stories[i], reactionsEnabled),
            );
            final right = (i + 1 < stories.length)
                ? RepaintBoundary(
                    child: _memoCard(stories[i + 1], reactionsEnabled),
                  )
                : null;
            rows.add(
              Padding(
                padding: EdgeInsets.only(
                  bottom: i + 2 < stories.length ? AppSpacing.md : 0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: left),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: right ?? const SizedBox.shrink()),
                  ],
                ),
              ),
            );
          }
          return Column(children: rows);
        }

        return Column(
          children: [
            for (var i = 0; i < stories.length; i++) ...[
              RepaintBoundary(child: _memoCard(stories[i], reactionsEnabled)),
              if (i < stories.length - 1) const SizedBox(height: AppSpacing.md),
            ],
          ],
        );
      },
    );
  }

  Widget _memoCard(GoblinConspiracyStoryModel story, bool reactionsEnabled) {
    return GoblinMemoCard(
      story: story,
      reactionsEnabled: reactionsEnabled,
      onVote: (voteType) async {
        final res = await ref
            .read(goblinConspiracyActionsProvider)
            .voteStory(storyId: story.id, voteType: voteType);
        if (!mounted) return;
        if (res.error != null) {
          InAppNotification.info(context, res.error!);
        }
      },
    );
  }
}

class _ConspiracyCommandBar extends StatelessWidget {
  final bool gameEnabled;
  final bool storiesEnabled;
  final int effectiveTab;
  final int caseCount;
  final int storyCount;
  final int solvedCount;
  final int bestScore;
  final int maxCombo;
  final Color crimson;
  final Color emerald;
  final Color amber;
  final Color primary;
  final ValueChanged<int> onSelectTab;

  const _ConspiracyCommandBar({
    required this.gameEnabled,
    required this.storiesEnabled,
    required this.effectiveTab,
    required this.caseCount,
    required this.storyCount,
    required this.solvedCount,
    required this.bestScore,
    required this.maxCombo,
    required this.crimson,
    required this.emerald,
    required this.amber,
    required this.primary,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GlassContainer(
      enableBlur: false,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 680;
          final tabsWidget = Row(
            children: [
              if (gameEnabled)
                Expanded(
                  flex: isWide ? 0 : 1,
                  child: _UnderlineTabItem(
                    icon: Symbols.hub,
                    label: context.l10n.goblinMysteryBoardTab(caseCount),
                    selected: effectiveTab == 0,
                    accent: crimson,
                    onTap: () => onSelectTab(0),
                  ),
                ),
              if (storiesEnabled)
                Expanded(
                  flex: isWide ? 0 : 1,
                  child: _UnderlineTabItem(
                    icon: Symbols.auto_stories,
                    label: context.l10n.goblinGossipTab(storyCount),
                    selected: effectiveTab == 1,
                    accent: crimson,
                    onTap: () => onSelectTab(1),
                  ),
                ),
            ],
          );

          final statWidgets = [
            _StatReadout(
              label: 'SOLVED',
              value: '$solvedCount/$caseCount',
              color: emerald,
            ),
            _StatReadout(
              label: 'SCORE',
              value: '$bestScore',
              color: primary,
            ),
            _StatReadout(
              label: 'BEST STREAK',
              value: 'x$maxCombo',
              color: amber,
            ),
          ];

          final metricsCluster = Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: isWide ? 0 : AppSpacing.sm,
            ),
            child: isWide
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      statWidgets[0],
                      const SizedBox(width: AppSpacing.md),
                      statWidgets[1],
                      const SizedBox(width: AppSpacing.md),
                      statWidgets[2],
                    ],
                  )
                : SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      runSpacing: AppSpacing.xs,
                      spacing: AppSpacing.sm,
                      children: statWidgets,
                    ),
                  ),
          );

          if (isWide) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                tabsWidget,
                if (gameEnabled) metricsCluster,
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.25),
                    ),
                  ),
                ),
                child: tabsWidget,
              ),
              if (gameEnabled) metricsCluster,
            ],
          );
        },
      ),
    );
  }
}

class _UnderlineTabItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _UnderlineTabItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = selected ? accent : cs.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? cs.onSurface : cs.onSurfaceVariant,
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
                color: selected ? accent : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaseDeckGrid extends StatelessWidget {
  final List<GoblinConspiracyCaseModel> cases;
  final int activeCaseId;
  final Color crimson;
  final Color emerald;
  final Color amber;
  final String Function(String) difficultyLabeler;
  final ValueChanged<int> onSelectCase;

  const _CaseDeckGrid({
    required this.cases,
    required this.activeCaseId,
    required this.crimson,
    required this.emerald,
    required this.amber,
    required this.difficultyLabeler,
    required this.onSelectCase,
  });

  @override
  Widget build(BuildContext context) {
    if (cases.length <= 1) {
      final single = cases.first;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.35),
          borderRadius:
              AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
          border: Border.all(
            color: crimson.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                '${single.caseNumber} · ${single.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: crimson,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              single.isSolved ? 'SOLVED' : difficultyLabeler(single.difficulty),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: single.isSolved ? emerald : amber,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 980 ? 3 : (w >= 580 ? 2 : 1);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cases.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: AppSpacing.sm,
            mainAxisSpacing: AppSpacing.sm,
            mainAxisExtent: 82,
          ),
          itemBuilder: (context, index) {
            final c = cases[index];
            final selected = c.id == activeCaseId;
            final cs = Theme.of(context).colorScheme;
            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius:
                    AniSurfaceStyle.buttonBorderRadiusOf(context, compact: true),
                onTap: () => onSelectCase(c.id),
                child: AnimatedContainer(
                  duration: AppMotion.selectionDuration,
                  curve: AppMotion.enterCurve,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? crimson.withValues(alpha: 0.12)
                        : cs.surfaceContainerHighest.withValues(alpha: 0.34),
                    borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(
                      context,
                      compact: true,
                    ),
                    border: Border.all(
                      color: selected
                          ? crimson
                          : cs.outlineVariant.withValues(alpha: 0.3),
                      width: selected ? 1.4 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              c.caseNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: selected ? crimson : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: (c.isSolved ? emerald : amber)
                                  .withValues(alpha: 0.14),
                              borderRadius:
                                  AniSurfaceStyle.badgeBorderRadiusOf(context),
                            ),
                            child: Text(
                              c.isSolved
                                  ? 'SOLVED'
                                  : difficultyLabeler(c.difficulty),
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: c.isSolved ? emerald : amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              c.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (selected)
                            Icon(Symbols.arrow_forward, size: 14, color: crimson),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _StatReadout extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatReadout({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w900,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
