import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AiringScheduleScreen extends ConsumerStatefulWidget {
  const AiringScheduleScreen({super.key});

  @override
  ConsumerState<AiringScheduleScreen> createState() =>
      _AiringScheduleScreenState();
}

class _AiringScheduleScreenState extends ConsumerState<AiringScheduleScreen> {
  Timer? _ticker;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  String _formatDayLabel(DateTime dt) => _weekdays[dt.weekday - 1];
  String _formatDateShort(DateTime dt) => '${_months[dt.month - 1]} ${dt.day}';
  String _formatTime(DateTime dt) {
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute $period';
  }

  @override
  void initState() {
    super.initState();
    // Periodic refresh every 30 seconds for live countdowns
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _formatCountdown(DateTime airTime) {
    final now = DateTime.now();
    final diff = airTime.difference(now);

    if (diff.isNegative) {
      final past = now.difference(airTime);
      if (past.inMinutes < 60) {
        return 'Aired ${past.inMinutes}m ago';
      } else if (past.inHours < 24) {
        return 'Aired ${past.inHours}h ${past.inMinutes % 60}m ago';
      } else {
        return 'Aired';
      }
    } else {
      if (diff.inDays > 0) {
        return 'In ${diff.inDays}d ${diff.inHours % 24}h';
      } else if (diff.inHours > 0) {
        return 'In ${diff.inHours}h ${diff.inMinutes % 60}m';
      } else if (diff.inMinutes > 0) {
        return 'In ${diff.inMinutes}m';
      } else {
        return 'Airing now!';
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final selectedOffset = ref.watch(selectedDayOffsetProvider);
    final scheduleAsync = ref.watch(airingScheduleProvider(selectedOffset));

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        titleSpacing: 0,
        backgroundColor: colorScheme.surface.withValues(alpha: 0.95),
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Symbols.arrow_back),
          tooltip: 'Back',
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go(AppRoutes.discover);
            }
          },
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Symbols.calendar_month,
                  color: colorScheme.primary, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Airing Calendar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Simulcast schedule & live episode countdowns',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Symbols.refresh),
            tooltip: 'Refresh schedule',
            onPressed: () {
              ref.invalidate(airingScheduleProvider(selectedOffset));
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: Column(
            children: [
              // 7-day selector pill bar
              _buildDaySelector(context, selectedOffset),

              const Divider(height: 1, thickness: 1),

              // Main list / grid with smooth day tab transition
              Expanded(
                child: AniContentSwitcher(
                  duration: AppMotion.tabDuration,
                  animateSize: false,
                  child: KeyedSubtree(
                    key: ValueKey(selectedOffset),
                    child: scheduleAsync.when(
                  loading: () => const ShimmerScheduleGrid(),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    subject: 'broadcast schedule',
                    onRetry: () => ref.invalidate(
                        airingScheduleProvider(selectedOffset)),
                  ),
                  data: (items) {
                    if (items.isEmpty) {
                      return const EmptyStateWidget(
                        icon: Symbols.event_busy,
                        title: 'No broadcasts scheduled for this day',
                        message:
                            'Check adjacent days or check back during seasonal premieres.',
                      );
                    }

                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final paddingH = width < AppBreakpoints.mobile ? 12.0 : 16.0;
                        final spacing = width < AppBreakpoints.mobile ? 8.0 : 16.0;
                        final crossAxisCount = (width / 320).floor().clamp(3, 5);
                        final cardWidth =
                            (width - (paddingH * 2) - ((crossAxisCount - 1) * spacing)) /
                                crossAxisCount;
                        final useCompactVertical = cardWidth < 235.0;
                        final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
                        final mainAxisExtent = useCompactVertical
                            ? (cardWidth * 1.35) + (68 * textScale)
                            : 148 * textScale;

                        return GridView.builder(
                          key: PageStorageKey<String>('schedule_grid_$selectedOffset'),
                          padding: EdgeInsets.all(paddingH),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: spacing,
                            mainAxisSpacing: spacing,
                            mainAxisExtent: mainAxisExtent,
                          ),
                          itemCount: items.length,
                          itemBuilder: (context, index) => _buildScheduleCard(
                            context,
                            items[index],
                            compactVertical: useCompactVertical,
                          ),
                        );
                      },
                    );
                  },
                ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDaySelector(BuildContext context, int selectedOffset) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final now = DateTime.now();

    // 7 Days: -1 to +5
    final days = List.generate(7, (i) => i - 1);

    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final offset = days[index];
          final targetDate = now.add(Duration(days: offset));
          final isSelected = offset == selectedOffset;

          String dayLabel;
          if (offset == 0) {
            dayLabel = 'Today';
          } else if (offset == -1) {
            dayLabel = 'Yesterday';
          } else if (offset == 1) {
            dayLabel = 'Tomorrow';
          } else {
            dayLabel = _formatDayLabel(targetDate);
          }

          final dateStr = _formatDateShort(targetDate);

          return InkWell(
            onTap: () {
              ref.read(selectedDayOffsetProvider.notifier).state = offset;
            },
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.outlineVariant.withValues(alpha: 0.3),
                  width: isSelected ? 1.5 : 1,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dayLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: isSelected
                          ? colorScheme.onPrimary
                          : colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateStr,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                      color: isSelected
                          ? colorScheme.onPrimary.withValues(alpha: 0.85)
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScheduleCard(
    BuildContext context,
    AiringScheduleItem item, {
    bool compactVertical = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final airTime = item.airingDateTime;
    final timeStr = _formatTime(airTime);
    final countdownStr = _formatCountdown(airTime);
    final isAired = airTime.isBefore(DateTime.now());

    void openDetail() {
      final initialAnime = AnimeModel(
        id: item.animeId,
        anilistId: item.animeId,
        titleRomaji: item.titleRomaji,
        titleEnglish: item.titleEnglish,
        coverImageLarge: item.coverImage,
        format: item.format,
        genres: item.genres,
        avgScore: item.averageScore,
      );
      context.push(AppRoutes.animeDetailRoute(item.animeId), extra: initialAnime);
    }

    if (compactVertical) {
      return InkWell(
        onTap: openDetail,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: colorScheme.surfaceContainerHighest,
                        child: item.coverImage != null
                            ? CachedNetworkImage(
                                imageUrl: item.coverImage!,
                                fit: BoxFit.cover,
                                placeholder: (_, _) => Container(color: colorScheme.surfaceContainerHighest),
                                errorWidget: (_, _, _) => Center(
                                  child: Icon(Symbols.movie, color: colorScheme.onSurfaceVariant),
                                ),
                              )
                            : Center(
                                child: Icon(Symbols.movie, color: colorScheme.onSurfaceVariant),
                              ),
                      ),
                      Positioned(
                        top: 5,
                        left: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Ep ${item.episode}',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 5,
                        left: 5,
                        right: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: isAired
                                ? Colors.black.withValues(alpha: 0.68)
                                : AppColors.watching.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '$timeStr • $countdownStr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: isAired ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(7, 6, 7, 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        height: 1.15,
                      ),
                    ),
                    if (item.format != null || item.averageScore != null) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (item.format != null)
                            Expanded(
                              child: Text(
                                item.format!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          if (item.averageScore != null)
                            Text(
                              (item.averageScore! > 10
                                      ? item.averageScore! / 10
                                      : item.averageScore!)
                                  .toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: openDetail,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 132),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            width: 1,
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cover Image
              ClipRRect(
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(12),
                ),
                child: Container(
                  width: 90,
                  color: colorScheme.surfaceContainerHighest,
                  child: item.coverImage != null
                      ? CachedNetworkImage(
                          imageUrl: item.coverImage!,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(color: colorScheme.surfaceContainerHighest),
                          errorWidget: (context, error, stackTrace) => Center(
                            child: Icon(Symbols.movie,
                                color: colorScheme.onSurfaceVariant),
                          ),
                        )
                      : Center(
                          child: Icon(Symbols.movie,
                              color: colorScheme.onSurfaceVariant),
                        ),
                ),
              ),

              // Details
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              // Episode Badge
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Ep ${item.episode}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),

                              // Time
                              Expanded(
                                child: Text(
                                  timeStr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),

                              // Countdown pill
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: isAired
                                        ? Colors.grey.withValues(alpha: 0.2)
                                        : AppColors.watching.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isAired
                                            ? Symbols.check_circle
                                            : Symbols.timer,
                                        size: 11,
                                        color: isAired
                                            ? colorScheme.onSurfaceVariant
                                            : AppColors.watching,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          countdownStr,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: isAired
                                                ? colorScheme.onSurfaceVariant
                                                : AppColors.watching,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Title
                          Text(
                            item.displayTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Genres & Score
                      Row(
                        children: [
                          if (item.format != null) ...[
                            Text(
                              item.format!,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (item.genres.isNotEmpty)
                            Expanded(
                              child: Text(
                                item.genres.take(2).join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          if (item.averageScore != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.planToWatch.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: AppColors.planToWatch.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                (item.averageScore! > 10
                                        ? item.averageScore! / 10
                                        : item.averageScore!)
                                    .toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.planToWatch,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
