import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

typedef ScheduleCardBuilder = Widget Function(
  BuildContext context,
  AiringScheduleItem item, {
  bool isCompactCard,
});

/// Shared card sizing contract for both Airing Schedule Grid and Tree views so
/// cards keep identical widths and heights across view switches.
class ScheduleGridMetrics {
  final double paddingH;
  final double spacing;
  final int crossAxisCount;
  final bool isMobileGrid;
  final double cardWidth;
  final double cardHeight;

  const ScheduleGridMetrics({
    required this.paddingH,
    required this.spacing,
    required this.crossAxisCount,
    required this.isMobileGrid,
    required this.cardWidth,
    required this.cardHeight,
  });

  factory ScheduleGridMetrics.fromWidth({
    required double width,
    required double textScale,
    double? densityPadH,
    double? densityGap,
  }) {
    final isMobileGrid = width < AppBreakpoints.mobile;
    final paddingH = densityPadH ?? (isMobileGrid ? 12.0 : 16.0);
    final spacing = densityGap ?? (isMobileGrid ? 10.0 : 12.0);
    final crossAxisCount = isMobileGrid
        ? 1
        : (width < AppBreakpoints.tablet
            ? 2
            : (width / 380).floor().clamp(2, 4));
    final innerWidth =
        (width - (paddingH * 2) - (spacing * (crossAxisCount - 1)))
            .clamp(0.0, double.infinity);
    final cardWidth = innerWidth / crossAxisCount;
    final clampedScale = textScale.clamp(1.0, 1.3);
    final cardHeight = (isMobileGrid ? 152.0 : 158.0) * clampedScale;

    return ScheduleGridMetrics(
      paddingH: paddingH,
      spacing: spacing,
      crossAxisCount: crossAxisCount,
      isMobileGrid: isMobileGrid,
      cardWidth: cardWidth,
      cardHeight: cardHeight,
    );
  }
}

/// Chronological top-to-bottom alternating Tree timeline for Airing Schedule items.
///
/// On wide viewports (`>= 760px`), draws a central vertical trunk with alternating
/// left/right branches (`index.isEven` -> Left card, `index.isOdd` -> Right card)
/// paired with time & countdown milestone badges on the opposite side. On narrow
/// viewports (`< 760px`), stacks cleanly against a left-rail trunk so cards never cramp.
class ScheduleTreeTimelineView extends StatelessWidget {
  final int selectedDayOffset;
  final List<AiringScheduleItem> items;
  final ScheduleCardBuilder cardBuilder;
  final String Function(DateTime localDt) formatShortTimeZone;
  final String Function(DateTime airTime) formatCountdown;

  const ScheduleTreeTimelineView({
    super.key,
    required this.selectedDayOffset,
    required this.items,
    required this.cardBuilder,
    required this.formatShortTimeZone,
    required this.formatCountdown,
  });

  @override
  Widget build(BuildContext context) {
    final sorted = [...items]..sort((a, b) => a.airingAt.compareTo(b.airingAt));
    final now = DateTime.now();
    final firstUpcomingIndex = selectedDayOffset == 0
        ? sorted.indexWhere((e) => !e.airingDateTime.isBefore(now))
        : -1;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isAlternatingDesktop = width >= AppBreakpoints.mobile;
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final sp = context.aniSpacing;
        final metrics = ScheduleGridMetrics.fromWidth(
          width: width,
          textScale: textScale,
          densityPadH: sp.pagePadH,
          densityGap: sp.gridGap,
        );
        const trunkWidth = 56.0;
        final branchWingWidth =
            ((width - (metrics.paddingH * 2) - trunkWidth) / 2)
                .clamp(0.0, double.infinity);
        final treeCardWidth = isAlternatingDesktop
            ? math.min(metrics.cardWidth, branchWingWidth)
            : double.infinity;
        final useCompactCard =
            !isAlternatingDesktop || treeCardWidth < 340.0;

        return ListView.builder(
          key: PageStorageKey<String>('schedule_tree_$selectedDayOffset'),
          padding: EdgeInsets.symmetric(
            horizontal: metrics.paddingH,
            vertical: 16,
          ),
          itemCount: sorted.length,
          itemBuilder: (context, index) {
            final item = sorted[index];
            final airTime = item.airingDateTime;
            final isAired = airTime.isBefore(now);
            final isNextUp = index == firstUpcomingIndex;
            final showNowDivider =
                isNextUp && firstUpcomingIndex > 0;

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showNowDivider)
                  _TimelineNowDivider(
                    isAlternatingDesktop: isAlternatingDesktop,
                  ),
                isAlternatingDesktop
                    ? _DesktopAlternatingBranchRow(
                        key: ValueKey('schedule_tree_node_${item.id}'),
                        index: index,
                        totalCount: sorted.length,
                        item: item,
                        cardWidth: treeCardWidth,
                        cardHeight: metrics.cardHeight,
                        isAired: isAired,
                        isNextUp: isNextUp,
                        cardWidget: cardBuilder(
                          context,
                          item,
                          isCompactCard: useCompactCard,
                        ),
                        tzShort: formatShortTimeZone(airTime),
                        countdownLabel: formatCountdown(airTime),
                      )
                    : _MobileLeftTrunkRow(
                        key: ValueKey('schedule_tree_node_${item.id}'),
                        index: index,
                        totalCount: sorted.length,
                        item: item,
                        cardHeight: metrics.cardHeight,
                        isAired: isAired,
                        isNextUp: isNextUp,
                        cardWidget: cardBuilder(
                          context,
                          item,
                          isCompactCard: true,
                        ),
                        tzShort: formatShortTimeZone(airTime),
                        countdownLabel: formatCountdown(airTime),
                      ),
              ],
            );
          },
        );
      },
    );
  }
}

class _TimelineNowDivider extends StatelessWidget {
  final bool isAlternatingDesktop;

  const _TimelineNowDivider({required this.isAlternatingDesktop});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.watching.withValues(alpha: 0.16),
        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
        border: Border.all(color: AppColors.watching.withValues(alpha: 0.48)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Symbols.schedule, size: 13, color: AppColors.watching),
          SizedBox(width: 5),
          Text(
            'UP NEXT',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.watching,
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (isAlternatingDesktop) ...[
            Expanded(
              child: Divider(
                height: 1,
                color: cs.primary.withValues(alpha: 0.35),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: badge,
            ),
            Expanded(
              child: Divider(
                height: 1,
                color: cs.primary.withValues(alpha: 0.35),
              ),
            ),
          ] else ...[
            const SizedBox(width: 34),
            badge,
            const SizedBox(width: 8),
            Expanded(
              child: Divider(
                height: 1,
                color: cs.primary.withValues(alpha: 0.35),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DesktopAlternatingBranchRow extends StatelessWidget {
  final int index;
  final int totalCount;
  final AiringScheduleItem item;
  final double cardWidth;
  final double cardHeight;
  final bool isAired;
  final bool isNextUp;
  final Widget cardWidget;
  final String tzShort;
  final String countdownLabel;

  const _DesktopAlternatingBranchRow({
    super.key,
    required this.index,
    required this.totalCount,
    required this.item,
    required this.cardWidth,
    required this.cardHeight,
    required this.isAired,
    required this.isNextUp,
    required this.cardWidget,
    required this.tzShort,
    required this.countdownLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isLeftCard = index.isEven;
    final trunkColor = isAired
        ? cs.outlineVariant.withValues(alpha: 0.45)
        : cs.primary.withValues(alpha: 0.55);
    final nodeColor = isNextUp
        ? AppColors.watching
        : (isAired ? cs.onSurfaceVariant : cs.primary);

    final timeMilestone = _TreeTimeMilestonePill(
      item: item,
      tzShort: tzShort,
      countdownLabel: countdownLabel,
      isAired: isAired,
      isNextUp: isNextUp,
      alignRight: !isLeftCard,
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left Branch Wing
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: isLeftCard
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        key: ValueKey('schedule_tree_left_${item.id}'),
                        width: cardWidth,
                        height: cardHeight,
                        child: cardWidget,
                      ),
                    )
                  : Align(
                      alignment: Alignment.centerRight,
                      child: timeMilestone,
                    ),
            ),
          ),

          // Center Vertical Trunk & Node Connector
          SizedBox(
            width: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: 2.5,
                        color: index == 0 ? Colors.transparent : trunkColor,
                      ),
                    ),
                    Expanded(
                      child: Container(
                        width: 2.5,
                        color: index == totalCount - 1
                            ? Colors.transparent
                            : trunkColor,
                      ),
                    ),
                  ],
                ),
                // Horizontal branch arm extending toward active card wing
                Align(
                  alignment: isLeftCard
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: Container(
                    width: 28,
                    height: 2,
                    color: nodeColor.withValues(alpha: 0.65),
                  ),
                ),
                // Center Circular Node
                Container(
                  width: isNextUp ? 18 : 13,
                  height: isNextUp ? 18 : 13,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isNextUp ? nodeColor : cs.surface,
                    border: Border.all(
                      color: nodeColor,
                      width: isNextUp ? 3 : 2.5,
                    ),
                    boxShadow: isNextUp
                        ? [
                            BoxShadow(
                              color: nodeColor.withValues(alpha: 0.45),
                              blurRadius: 10,
                              spreadRadius: 2,
                            ),
                          ]
                        : null,
                  ),
                ),
              ],
            ),
          ),

          // Right Branch Wing
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: !isLeftCard
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        key: ValueKey('schedule_tree_right_${item.id}'),
                        width: cardWidth,
                        height: cardHeight,
                        child: cardWidget,
                      ),
                    )
                  : Align(
                      alignment: Alignment.centerLeft,
                      child: timeMilestone,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileLeftTrunkRow extends StatelessWidget {
  final int index;
  final int totalCount;
  final AiringScheduleItem item;
  final double cardHeight;
  final bool isAired;
  final bool isNextUp;
  final Widget cardWidget;
  final String tzShort;
  final String countdownLabel;

  const _MobileLeftTrunkRow({
    super.key,
    required this.index,
    required this.totalCount,
    required this.item,
    required this.cardHeight,
    required this.isAired,
    required this.isNextUp,
    required this.cardWidget,
    required this.tzShort,
    required this.countdownLabel,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final trunkColor = isAired
        ? cs.outlineVariant.withValues(alpha: 0.45)
        : cs.primary.withValues(alpha: 0.55);
    final nodeColor = isNextUp
        ? AppColors.watching
        : (isAired ? cs.onSurfaceVariant : cs.primary);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: 2.5,
                        color: index == 0 ? Colors.transparent : trunkColor,
                      ),
                    ),
                    Expanded(
                      child: Container(
                        width: 2.5,
                        color: index == totalCount - 1
                            ? Colors.transparent
                            : trunkColor,
                      ),
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    width: 15,
                    height: 2,
                    color: nodeColor.withValues(alpha: 0.65),
                  ),
                ),
                Container(
                  width: isNextUp ? 16 : 12,
                  height: isNextUp ? 16 : 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isNextUp ? nodeColor : cs.surface,
                    border: Border.all(
                      color: nodeColor,
                      width: 2.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                left: index.isOdd ? 10 : 2,
                top: 6,
                bottom: 8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TreeTimeMilestonePill(
                    item: item,
                    tzShort: tzShort,
                    countdownLabel: countdownLabel,
                    isAired: isAired,
                    isNextUp: isNextUp,
                    alignRight: false,
                    compact: true,
                  ),
                  const SizedBox(height: 6),
                  SizedBox(height: cardHeight, child: cardWidget),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TreeTimeMilestonePill extends StatelessWidget {
  final AiringScheduleItem item;
  final String tzShort;
  final String countdownLabel;
  final bool isAired;
  final bool isNextUp;
  final bool alignRight;
  final bool compact;

  const _TreeTimeMilestonePill({
    required this.item,
    required this.tzShort,
    required this.countdownLabel,
    required this.isAired,
    required this.isNextUp,
    required this.alignRight,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final localeName = Localizations.localeOf(context).toLanguageTag();
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final airTime = item.airingDateTime;
    final localStr = '${DateFormat.jm(localeName).format(airTime)} $tzShort';
    final utcStr = '${DateFormat.jm(localeName).format(airTime.toUtc())} UTC';
    final accent = isNextUp
        ? AppColors.watching
        : (isAired ? cs.onSurfaceVariant : cs.primary);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 12,
        vertical: compact ? 6 : 9,
      ),
      decoration: BoxDecoration(
        color: isNextUp
            ? AppColors.watching.withValues(alpha: 0.12)
            : AppSurfaces.cardFill(context),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(
          color: isNextUp
              ? AppColors.watching.withValues(alpha: 0.45)
              : cs.outlineVariant.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: alignRight ? WrapAlignment.end : WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                isAired ? Symbols.check_circle : Symbols.schedule,
                size: 14,
                color: accent,
              ),
              Text(
                localStr,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 12.5 : 13.5,
                  color: cs.onSurface,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                ),
                child: Text(
                  countdownLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 3),
            Text(
              '${l10n.epShort(item.episode)} · $utcStr',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
