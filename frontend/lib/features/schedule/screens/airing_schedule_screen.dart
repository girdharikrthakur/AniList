import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/anime_l10n_mapper.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/schedule/models/airing_schedule_model.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/features/schedule/widgets/schedule_tree_timeline_view.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/empty_state.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/streaming_platform_icon.dart';

class AiringScheduleScreen extends ConsumerStatefulWidget {
  const AiringScheduleScreen({super.key});

  @override
  ConsumerState<AiringScheduleScreen> createState() =>
      _AiringScheduleScreenState();
}

class _AiringScheduleScreenState extends ConsumerState<AiringScheduleScreen> {
  Timer? _ticker;
  late final AppLifecycleListener _lifecycleListener;

  String _formatDayLabel(DateTime dt, String localeName) => DateFormat.E(localeName).format(dt);
  String _formatDateShort(DateTime dt, String localeName) => DateFormat.MMMd(localeName).format(dt);
  String _formatTime(DateTime dt, String localeName) => DateFormat.jm(localeName).format(dt);

  static String _formatShortTimeZone(DateTime localDt) {
    final raw = localDt.timeZoneName.trim();
    const knownZones = <String, String>{
      'india standard time': 'IST',
      'indian standard time': 'IST',
      'japan standard time': 'JST',
      'korea standard time': 'KST',
      'china standard time': 'CST',
      'eastern standard time': 'EST',
      'eastern daylight time': 'EDT',
      'central standard time': 'CST',
      'central daylight time': 'CDT',
      'mountain standard time': 'MST',
      'mountain daylight time': 'MDT',
      'pacific standard time': 'PST',
      'pacific daylight time': 'PDT',
      'greenwich mean time': 'GMT',
      'coordinated universal time': 'UTC',
      'british summer time': 'BST',
      'central european time': 'CET',
      'central european summer time': 'CEST',
      'australian eastern standard time': 'AEST',
      'australian eastern daylight time': 'AEDT',
      'singapore standard time': 'SGT',
    };
    final mapped = knownZones[raw.toLowerCase()];
    if (mapped != null) return mapped;
    if (raw.isNotEmpty && raw.length <= 5 && !raw.contains(' ')) {
      return raw.toUpperCase();
    }
    final offset = localDt.timeZoneOffset;
    if (offset.inMinutes == 330) return 'IST';
    final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length >= 2 && words.length <= 4) {
      final initials = words.map((w) => w[0].toUpperCase()).join();
      if (initials.length >= 2 && initials.length <= 5) return initials;
    }
    final sign = offset.isNegative ? '-' : '+';
    final absMin = offset.inMinutes.abs();
    final hh = absMin ~/ 60;
    final mm = absMin % 60;
    return mm == 0 ? 'UTC$sign$hh' : 'UTC$sign$hh:${mm.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _startTicker();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        setState(() {});
        _startTicker();
      },
      onInactive: _stopTicker,
      onPause: _stopTicker,
      onHide: _stopTicker,
    );
  }

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _stopTicker();
    super.dispose();
  }

  String _formatCountdown(AppLocalizations l10n, DateTime airTime) {
    final now = DateTime.now();
    final diff = airTime.difference(now);

    if (diff.isNegative) {
      final past = now.difference(airTime);
      if (past.inMinutes < 60) {
        return l10n.scheduleAiredMinutesAgo(past.inMinutes);
      } else if (past.inHours < 24) {
        return l10n.scheduleAiredHoursAgo(past.inHours, past.inMinutes % 60);
      } else {
        return l10n.scheduleAired;
      }
    } else {
      if (diff.inDays > 0) {
        return l10n.scheduleInDaysHours(diff.inDays, diff.inHours % 24);
      } else if (diff.inHours > 0) {
        return l10n.scheduleInHoursMinutes(diff.inHours, diff.inMinutes % 60);
      } else if (diff.inMinutes > 0) {
        return l10n.scheduleInMinutes(diff.inMinutes);
      } else {
        return l10n.scheduleAiringNow;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final selectedOffset = ref.watch(selectedDayOffsetProvider);
    final viewMode = ref.watch(scheduleViewModeProvider);
    final scheduleAsync = ref.watch(airingScheduleProvider(selectedOffset));

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Symbols.arrow_back),
          tooltip: l10n.back,
          onPressed: () {
            if (context.canPop()) {
              context.pop();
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
                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                  context,
                  compact: true,
                ),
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
                    l10n.scheduleAiringCalendar,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    l10n.scheduleSubtitle,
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
          const NotificationInboxBellButton(),
          IconButton(
            icon: const Icon(Symbols.refresh),
            tooltip: l10n.scheduleRefreshTooltip,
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
          constraints: BoxConstraints(maxWidth: AniSurfaceStyle.maxContentWidthOf(context)),
          child: Column(
            children: [
              // 7-day selector pill bar
              _buildDaySelector(context, selectedOffset),

              // Schedule filter strip (Watching-only, Dubbed-only, Regional language)
              _buildScheduleFiltersBar(context),

              const Divider(height: 1, thickness: 1),

              // Main list / grid / tree with smooth day & view mode transition
              Expanded(
                child: AniContentSwitcher(
                  duration: AppMotion.tabDuration,
                  animateSize: false,
                  child: KeyedSubtree(
                    key: ValueKey((selectedOffset, viewMode)),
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
                      return EmptyStateWidget(
                        icon: Symbols.event_busy,
                        title: l10n.scheduleNoBroadcastsTitle,
                        message: l10n.scheduleNoBroadcastsMsg,
                      );
                    }

                    if (viewMode == ScheduleViewMode.tree) {
                      return ScheduleTreeTimelineView(
                        selectedDayOffset: selectedOffset,
                        items: items,
                        cardBuilder: _buildScheduleCard,
                        formatShortTimeZone: _formatShortTimeZone,
                        formatCountdown: (airTime) => _formatCountdown(l10n, airTime),
                      );
                    }

                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final sp = context.aniSpacing;
                        final metrics = ScheduleGridMetrics.fromWidth(
                          width: constraints.maxWidth,
                          textScale: MediaQuery.textScalerOf(context).scale(1.0),
                          densityPadH: sp.pagePadH,
                          densityGap: sp.gridGap,
                        );

                        return GridView.builder(
                          key: PageStorageKey<String>('schedule_grid_$selectedOffset'),
                          padding: EdgeInsets.all(metrics.paddingH),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: metrics.crossAxisCount,
                            crossAxisSpacing: metrics.spacing,
                            mainAxisSpacing: metrics.spacing,
                            mainAxisExtent: metrics.cardHeight,
                          ),
                          itemCount: items.length,
                          itemBuilder: (context, index) => _buildScheduleCard(
                            context,
                            items[index],
                            isCompactCard: metrics.isMobileGrid,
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

  static const List<String> _extraDubLanguages = [
    'Tamil',
    'Telugu',
    'Spanish',
    'Portuguese',
    'French',
    'German',
    'Korean',
    'Italian',
  ];

  Widget _buildScheduleFiltersBar(BuildContext context) {
    final watchingOnly = ref.watch(scheduleWatchingOnlyProvider);
    final audioLanguage = ref.watch(scheduleAudioLanguageProvider);
    final viewMode = ref.watch(scheduleViewModeProvider);
    final dropdownValue =
        (audioLanguage != null && _extraDubLanguages.contains(audioLanguage))
            ? audioLanguage
            : '_all';

    void toggleChipLanguage(String lang) {
      final nextLang = audioLanguage == lang ? null : lang;
      ref.read(scheduleAudioLanguageProvider.notifier).state = nextLang;
      ref.read(scheduleDubbedOnlyProvider.notifier).state = false;
    }

    final filterChips = <Widget>[
      AniFilterChip(
        isSelected: watchingOnly,
        icon: Symbols.playlist_play,
        label: 'Watching Only',
        onTap: () =>
            ref.read(scheduleWatchingOnlyProvider.notifier).state =
                !watchingOnly,
      ),
      AniFilterChip(
        isSelected: audioLanguage == 'Hindi',
        label: 'Hindi',
        onTap: () => toggleChipLanguage('Hindi'),
      ),
      AniFilterChip(
        isSelected: audioLanguage == 'English',
        label: 'English',
        onTap: () => toggleChipLanguage('English'),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 168, maxWidth: 236),
        child: AniDropdown<String>(
          value: dropdownValue,
          height: 32,
          menuMinWidth: 210,
          menuAlign: Alignment.centerLeft,
          menuHeader: 'Dub Language',
          triggerLabelBuilder: (selected) =>
              (selected == null || selected.value == '_all')
                  ? 'Dubs: All Languages'
                  : 'Dubs: ${selected.label}',
          items: [
            const AniDropdownItem<String>(
              value: '_all',
              label: 'All Languages',
              icon: Symbols.translate,
            ),
            for (final lang in _extraDubLanguages)
              AniDropdownItem<String>(
                value: lang,
                label: lang,
                icon: Symbols.record_voice_over,
              ),
          ],
          onChanged: (val) {
            ref.read(scheduleAudioLanguageProvider.notifier).state =
                val == '_all' ? null : val;
            ref.read(scheduleDubbedOnlyProvider.notifier).state = false;
          },
        ),
      ),
    ];

    final viewModeSwitcher = _ScheduleViewModeSwitcher(
      viewMode: viewMode,
      onChanged: (mode) =>
          ref.read(scheduleViewModeProvider.notifier).setViewMode(mode),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= AppBreakpoints.tablet) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.start,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: filterChips,
                  ),
                ),
                const SizedBox(width: 12),
                viewModeSwitcher,
              ],
            );
          }

          return SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                ...filterChips,
                viewModeSwitcher,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDaySelector(BuildContext context, int selectedOffset) {
    final l10n = context.l10n;
    final localeName = Localizations.localeOf(context).toLanguageTag();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final now = DateTime.now();

    // 7 Days: -1 to +5
    final days = List.generate(7, (i) => i - 1);

    final fadeBase = theme.scaffoldBackgroundColor;
    return Container(
      height: 76,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Stack(
        children: [
          ListView.separated(
            scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: days.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final offset = days[index];
          final targetDate = now.add(Duration(days: offset));
          final isSelected = offset == selectedOffset;

          String dayLabel;
          if (offset == 0) {
            dayLabel = l10n.scheduleToday;
          } else if (offset == -1) {
            dayLabel = l10n.scheduleYesterday;
          } else if (offset == 1) {
            dayLabel = l10n.scheduleTomorrow;
          } else {
            dayLabel = _formatDayLabel(targetDate, localeName);
          }

          final dateStr = _formatDateShort(targetDate, localeName);

          return InkWell(
            onTap: () {
              ref.read(selectedDayOffsetProvider.notifier).state = offset;
            },
            borderRadius: AniSurfaceStyle.navBorderRadiusOf(context),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primary
                    : AppSurfaces.cardFill(context),
                borderRadius: AniSurfaceStyle.navBorderRadiusOf(context),
                border: Border.all(
                  color: isSelected
                      ? colorScheme.primary
                      : AppSurfaces.borderColor(context),
                  width: isSelected ? 1.5 : 1,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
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
      Positioned(
        top: 0,
        bottom: 0,
        right: 0,
        width: 18,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  fadeBase.withValues(alpha: 0.0),
                  fadeBase.withValues(alpha: 0.85),
                ],
              ),
            ),
          ),
        ),
      ),
        ],
      ),
  );
  }

  Widget _buildScheduleCard(
    BuildContext context,
    AiringScheduleItem item, {
    bool isCompactCard = false,
  }) {
    final l10n = context.l10n;
    final localeName = Localizations.localeOf(context).toLanguageTag();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final airTime = item.airingDateTime;
    final tzShort = _formatShortTimeZone(airTime);
    final localTimeStr = '${_formatTime(airTime, localeName)} $tzShort';
    final utcTimeStr = '${_formatTime(airTime.toUtc(), localeName)} UTC';
    final countdownStr = _formatCountdown(l10n, airTime);
    final isAired = airTime.isBefore(DateTime.now());
    final gridBorderColor = colorScheme.outlineVariant.withValues(alpha: 0.22);

    final episodeText = item.episodes != null && item.episodes! > 0
        ? '${l10n.epShort(item.episode)} / ${item.episodes}'
        : l10n.epShort(item.episode);
    final seasonText = item.seasonDisplayLabel;
    final typeGenreText = [
      if (item.format != null && item.format!.trim().isNotEmpty)
        AnimeL10nMapper.format(l10n, item.format!),
      ...item.genres.take(2),
    ].join(' · ');
    final dubCodes = item.regionalDubCodes;
    final audioLabel = dubCodes.isNotEmpty
        ? 'DUB ${dubCodes.take(2).join(' ')}'
        : (item.isDubbed ? 'DUB' : 'SUB');

    void openDetail() {
      final initialAnime = AnimeModel(
        id: item.animeId,
        anilistId: item.animeId,
        titleRomaji: item.titleRomaji,
        titleEnglish: item.titleEnglish,
        coverImageLarge: item.coverImage,
        format: item.format,
        season: item.season,
        seasonYear: item.seasonYear,
        episodes: item.episodes,
        genres: item.genres,
        avgScore: item.averageScore,
      );
      context.push(AppRoutes.animeDetailRoute(item.animeId), extra: initialAnime);
    }

    return RepaintBoundary(
      child: InkWell(
        onTap: openDetail,
        borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
        child: Container(
          decoration: AppSurfaces.cardDecoration(context),
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Column 1: Wider Full-height Cover Poster + vertical grid divider
              SizedBox(
                width: isCompactCard ? 106 : 122,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    border: Border(
                      right: BorderSide(color: gridBorderColor, width: 1),
                    ),
                  ),
                  child: item.coverImage != null
                      ? AniNetworkImage(
                          imageUrl: item.coverImage!,
                          memCacheWidth: 240,
                          fit: BoxFit.cover,
                          showRetryOnError: false,
                          placeholder: Container(
                            color: colorScheme.surfaceContainerHighest,
                          ),
                          errorWidget: Center(
                            child: Icon(
                              Symbols.movie,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : Center(
                          child: Icon(
                            Symbols.movie,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                ),
              ),

              // Columns 2 & 3: Title Header + 4-Row Table Grid
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Band: Title + Bell & Score Column
                    Container(
                      padding: const EdgeInsets.fromLTRB(8, 5, 6, 4),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: gridBorderColor, width: 1),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.displayTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                height: 1.12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item.averageScore != null) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.planToWatch
                                        .withValues(alpha: 0.16),
                                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                    border: Border.all(
                                      color: AppColors.planToWatch
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Text(
                                    (item.averageScore! > 10
                                            ? item.averageScore! / 10
                                            : item.averageScore!)
                                        .toStringAsFixed(1),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.planToWatch,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                              ],
                              AnimeReminderBellButton(
                                animeId: item.animeId,
                                animeTitle: item.displayTitle,
                                episode: item.episode,
                                airingAt: item.airingDateTime,
                                route: AppRoutes.animeDetailRoute(item.animeId),
                                compact: true,
                                scheduleContext: true,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Row 1: Episode | Countdown
                    Expanded(
                      child: _ScheduleTableRow(
                        borderColor: gridBorderColor,
                        left: _ScheduleCellData(
                          icon: Symbols.subscriptions,
                          iconColor: colorScheme.primary,
                          text: episodeText,
                          textColor: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                        right: _ScheduleCellData(
                          icon: isAired
                              ? Symbols.check_circle
                              : Symbols.timer,
                          iconColor: isAired
                              ? colorScheme.onSurfaceVariant
                              : AppColors.watching,
                          text: countdownStr,
                          textColor: isAired
                              ? colorScheme.onSurfaceVariant
                              : AppColors.watching,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),

                    // Row 2: Season (Session) | Format · Genres
                    Expanded(
                      child: _ScheduleTableRow(
                        borderColor: gridBorderColor,
                        left: _ScheduleCellData(
                          icon: Symbols.event_repeat,
                          iconColor: colorScheme.secondary,
                          text: seasonText,
                          textColor: colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                        right: _ScheduleCellData(
                          icon: Symbols.category,
                          iconColor: colorScheme.onSurfaceVariant,
                          text: typeGenreText.isNotEmpty ? typeGenreText : 'TV',
                          textColor: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),

                    // Row 3: Local Time | UTC Time
                    Expanded(
                      child: _ScheduleTableRow(
                        borderColor: gridBorderColor,
                        left: _ScheduleCellData(
                          icon: Symbols.schedule,
                          iconColor: colorScheme.primary,
                          text: localTimeStr,
                          textColor: colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                        right: _ScheduleCellData(
                          icon: Symbols.public,
                          iconColor: colorScheme.onSurfaceVariant,
                          text: utcTimeStr,
                          textColor: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),

                    // Row 4: Streaming Platform Icons | Audio Track Tag
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 3,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7),
                              decoration: BoxDecoration(
                                border: Border(
                                  right: BorderSide(
                                    color: gridBorderColor,
                                    width: 1,
                                  ),
                                ),
                              ),
                              alignment: Alignment.centerLeft,
                              child: item.watchPlatforms.isNotEmpty
                                  ? StreamingPlatformIconStrip(
                                      platforms: item.watchPlatforms,
                                      maxVisible: 2,
                                      iconSize: 14,
                                      showLabels: true,
                                    )
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Symbols.live_tv,
                                          size: 12,
                                          color: colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.7),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'TBA',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              alignment: Alignment.centerLeft,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Symbols.graphic_eq,
                                    size: 12,
                                    color: item.isDubbed
                                        ? colorScheme.primary
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      audioLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: item.isDubbed
                                            ? colorScheme.primary
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScheduleViewModeSwitcher extends StatelessWidget {
  final ScheduleViewMode viewMode;
  final ValueChanged<ScheduleViewMode> onChanged;

  const _ScheduleViewModeSwitcher({
    required this.viewMode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const Key('schedule_view_mode_switcher'),
      height: 32,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppSurfaces.cardFill(context),
        borderRadius: AniSurfaceStyle.navBorderRadiusOf(context),
        border: Border.all(color: AppSurfaces.borderColor(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ViewModePill(
            key: const Key('schedule_view_grid_btn'),
            icon: Symbols.grid_view,
            label: 'Grid',
            isSelected: viewMode == ScheduleViewMode.grid,
            onTap: () => onChanged(ScheduleViewMode.grid),
            cs: cs,
          ),
          const SizedBox(width: 2),
          _ViewModePill(
            key: const Key('schedule_view_tree_btn'),
            icon: Symbols.account_tree,
            label: 'Tree',
            isSelected: viewMode == ScheduleViewMode.tree,
            onTap: () => onChanged(ScheduleViewMode.tree),
            cs: cs,
          ),
        ],
      ),
    );
  }
}

class _ViewModePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final ColorScheme cs;

  const _ViewModePill({
    super.key,
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? cs.primary : Colors.transparent,
          borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? cs.onPrimary : cs.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected ? cs.onPrimary : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScheduleTableRow extends StatelessWidget {
  final Color borderColor;
  final Widget left;
  final Widget right;

  const _ScheduleTableRow({
    required this.borderColor,
    required this.left,
    required this.right,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              decoration: BoxDecoration(
                border: Border(
                  right: BorderSide(color: borderColor, width: 1),
                ),
              ),
              alignment: Alignment.centerLeft,
              child: left,
            ),
          ),
          Expanded(
            flex: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              alignment: Alignment.centerLeft,
              child: right,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleCellData extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String text;
  final Color textColor;
  final FontWeight fontWeight;

  const _ScheduleCellData({
    required this.icon,
    required this.iconColor,
    required this.text,
    required this.textColor,
    this.fontWeight = FontWeight.w500,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: iconColor),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: fontWeight,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }
}
