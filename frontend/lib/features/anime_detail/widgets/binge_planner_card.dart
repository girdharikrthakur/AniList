import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Interactive Binge Planner & Airing Schedule Countdown card.
/// Calculates estimated completion dates, net runtime, and target daily pace.
class BingePlannerCard extends StatefulWidget {
  final AnimeDetailModel anime;
  final int currentProgress;

  const BingePlannerCard({
    super.key,
    required this.anime,
    this.currentProgress = 0,
  });

  @override
  State<BingePlannerCard> createState() => _BingePlannerCardState();
}

class _BingePlannerCardState extends State<BingePlannerCard> {
  double _episodesPerDay = 2.0;
  bool _netRuntimeOnly = true;
  bool _targetDateMode = false;
  DateTime _targetDate = DateTime.now().add(const Duration(days: 7));

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String _formatShortDate(DateTime dt) {
    final wd = _weekdays[(dt.weekday - 1).clamp(0, 6)];
    final mo = _months[(dt.month - 1).clamp(0, 11)];
    return '$wd, $mo ${dt.day}';
  }

  String _formatDurationHours(int totalMinutes) {
    if (totalMinutes <= 0) return '0m';
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  String _formatCountdown(int seconds) {
    if (seconds <= 0) return 'Airing shortly';
    final d = seconds ~/ 86400;
    final h = (seconds % 86400) ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (d > 0) return '${d}d ${h}h ${m}m';
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _formatLocalTime(int unixSeconds) {
    final dt = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000, isUtc: true).toLocal();
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final minStr = dt.minute.toString().padLeft(2, '0');
    return '${_formatShortDate(dt)} at $hour12:$minStr $amPm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final anime = widget.anime;

    final totalEps = anime.episodes ?? (anime.episodesList.isNotEmpty ? anime.episodesList.length : null);
    final nextAiring = anime.nextAiringEpisode;

    // If neither total episodes nor airing countdown is known, don't clutter UI
    if ((totalEps == null || totalEps <= 0) && nextAiring == null) {
      return const SizedBox.shrink();
    }

    final remainingEps = totalEps != null ? (totalEps - widget.currentProgress).clamp(0, totalEps) : 0;
    final rawDuration = anime.duration;
    final fullEpMinutes = (rawDuration != null && rawDuration > 0) ? rawDuration : 24;
    final effectiveEpMinutes = (_netRuntimeOnly && fullEpMinutes > 5)
        ? (fullEpMinutes - 3).clamp(5, fullEpMinutes)
        : fullEpMinutes;
    final remainingMinutes = remainingEps * effectiveEpMinutes;

    int estimatedDays = 0;
    DateTime finishDate = DateTime.now();
    double computedPace = _episodesPerDay;

    if (remainingEps > 0) {
      if (_targetDateMode) {
        final daysDiff = _targetDate.difference(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day)).inDays.clamp(1, 365);
        estimatedDays = daysDiff;
        computedPace = (remainingEps / daysDiff).clamp(0.5, 24.0);
        finishDate = _targetDate;
      } else {
        estimatedDays = (remainingEps / _episodesPerDay).ceil();
        finishDate = DateTime.now().add(Duration(days: estimatedDays - 1));
      }
    }

    return GlassContainer(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.14),
                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                        context,
                        compact: true,
                      ),
                    ),
                    child: Icon(Symbols.bolt, size: 18, color: colorScheme.primary, fill: 1),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Binge Planner & Schedule',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          remainingEps > 0
                              ? '$remainingEps episodes left • ${_formatDurationHours(remainingMinutes)} net watch time'
                              : totalEps != null
                                  ? 'Completed all $totalEps episodes'
                                  : 'Ongoing broadcast schedule',
                          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  if (remainingEps > 0)
                    InkWell(
                      borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                      onTap: () => setState(() => _targetDateMode = !_targetDateMode),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: AppSurfaces.panelDecoration(
                          context,
                          radius: AniSurfaceStyle.chipRadiusOf(context),
                          borderColor: colorScheme.primary.withValues(alpha: 0.3),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _targetDateMode ? Symbols.speed : Symbols.calendar_month,
                              size: 14,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _targetDateMode ? 'Pace Mode' : 'Target Date',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),

              // Live Next Airing Countdown (if ongoing)
              if (nextAiring != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                    border: Border.all(color: colorScheme.primary.withValues(alpha: 0.32)),
                  ),
                  child: Row(
                    children: [
                      Icon(Symbols.schedule, size: 17, color: colorScheme.primary, fill: 1),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Episode ${nextAiring.episode} drops in ${_formatCountdown(nextAiring.timeUntilAiring)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: colorScheme.primary,
                              ),
                            ),
                            Text(
                              _formatLocalTime(nextAiring.airingAt),
                              style: TextStyle(fontSize: 10.5, color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Binge Calculator Controls (if remaining episodes > 0)
              if (remainingEps > 0) ...[
                const SizedBox(height: 12),
                AniContentSwitcher(
                  duration: AppMotion.selectionDuration,
                  child: !_targetDateMode
                      ? Column(
                          key: const ValueKey('pace_mode'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  'Daily Pace: ${_episodesPerDay.toInt()} ${_episodesPerDay.toInt() == 1 ? 'episode' : 'episodes'}/day',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  '~${_formatDurationHours(_episodesPerDay.toInt() * effectiveEpMinutes)} / day',
                                  style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 4,
                                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                              ),
                              child: Slider(
                                value: _episodesPerDay,
                                min: 1,
                                max: 12,
                                divisions: 11,
                                onChanged: (v) => setState(() => _episodesPerDay = v),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          key: const ValueKey('target_mode'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              borderRadius: AniSurfaceStyle.inputBorderRadiusOf(context),
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _targetDate,
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now().add(const Duration(days: 365)),
                                );
                                if (picked != null) {
                                  setState(() => _targetDate = picked);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: AppSurfaces.panelDecoration(context, radius: 10),
                                child: Row(
                                  children: [
                                    Icon(Symbols.event, size: 17, color: colorScheme.primary),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Target Deadline: ${_formatShortDate(_targetDate)}',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Change',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colorScheme.primary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ),
                ),
              ],
            ],
          ),

          // Finish Projection Runway (anchored at bottom for equal-height bento cards)
          if (remainingEps > 0)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: AppSurfaces.panelDecoration(context, radius: 10),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  _RunwayStat(
                    label: 'Finish By',
                    value: estimatedDays <= 1 ? 'Today' : _formatShortDate(finishDate),
                    highlight: true,
                  ),
                  _RunwayStat(
                    label: _targetDateMode ? 'Required Pace' : 'Days Needed',
                    value: _targetDateMode
                        ? '${computedPace.toStringAsFixed(1)} eps/day'
                        : '$estimatedDays ${estimatedDays == 1 ? 'day' : 'days'}',
                  ),
                  Tooltip(
                    message: 'Excludes ~3 mins of OP/ED per episode',
                    child: InkWell(
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      onTap: () => setState(() => _netRuntimeOnly = !_netRuntimeOnly),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _netRuntimeOnly ? Symbols.check_box : Symbols.check_box_outline_blank,
                              size: 16,
                              color: _netRuntimeOnly ? colorScheme.primary : colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Skip OP/ED',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RunwayStat extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _RunwayStat({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: highlight ? colorScheme.primary : colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
