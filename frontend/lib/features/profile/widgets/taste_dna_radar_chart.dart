import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/anime_detail/widgets/theme_song_vault_card.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Hexagonal Taste DNA Radar Chart & Archetype Card for the Profile screen.
class TasteDnaRadarCard extends ConsumerWidget {
  const TasteDnaRadarCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final profile = ref.watch(tasteDnaProvider);

    return GlassContainer(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.16),
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                    context,
                    compact: true,
                  ),
                ),
                child: Icon(Symbols.radar, size: 20, color: colorScheme.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Anime Taste DNA',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      profile.calibrationLabel,
                      style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  border: Border.all(color: colorScheme.primary.withValues(alpha: 0.35)),
                ),
                child: Text(
                  profile.archetypeTitle,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),
          Text(
            profile.archetypeDescription,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: colorScheme.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 16),

          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 520;
              final radarWidget = SizedBox(
                width: 240,
                height: 220,
                child: CustomPaint(
                  painter: _RadarChartPainter(
                    axes: profile.axes,
                    primaryColor: colorScheme.primary,
                    gridColor: colorScheme.outlineVariant.withValues(alpha: 0.35),
                    labelColor: colorScheme.onSurfaceVariant,
                    showPolygon: !profile.isUncalibrated &&
                        profile.axes.any((a) => a.value > 0.0),
                  ),
                ),
              );

              final barsWidget = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: profile.axes.map((axis) {
                  final pct = (axis.value * 100).round();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              axis.label,
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '$pct%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: axis.value,
                            minHeight: 5,
                            backgroundColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                            color: colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );

              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Center(child: radarWidget),
                    const SizedBox(width: 20),
                    Expanded(child: barsWidget),
                  ],
                );
              }
              return Column(
                children: [
                  Center(child: radarWidget),
                  const SizedBox(height: 14),
                  barsWidget,
                ],
              );
            },
          ),

          if (profile.isUncalibrated || profile.isUsingSeedCalibration) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Quick Calibrator (pick up to 3):',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (profile.isUsingSeedCalibration)
                  InkWell(
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    onTap: () => ref.read(tasteCalibrationSeedsProvider.notifier).clear(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                runAlignment: WrapAlignment.start,
                spacing: 6,
                runSpacing: 6,
                children: kTasteAxisLabels.map((axis) {
                  final selected = ref.watch(tasteCalibrationSeedsProvider).contains(axis);
                  return AniFilterChip(
                    label: axis,
                    isSelected: selected,
                    onTap: () =>
                        ref.read(tasteCalibrationSeedsProvider.notifier).toggleAxis(axis),
                  );
                }).toList(),
              ),
            ),
          ],

          if (profile.topGenres.isNotEmpty && !profile.isUsingSeedCalibration) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Signature Genres:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                ...profile.topGenres.map((g) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    ),
                    child: Text(
                      g,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  );
                }),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RadarChartPainter extends CustomPainter {
  final List<TasteAxisScore> axes;
  final Color primaryColor;
  final Color gridColor;
  final Color labelColor;
  final bool showPolygon;

  const _RadarChartPainter({
    required this.axes,
    required this.primaryColor,
    required this.gridColor,
    required this.labelColor,
    this.showPolygon = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.34;
    final sides = axes.length;
    if (sides < 3) return;

    final gridPaint = Paint()
      ..color = gridColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Draw 3 concentric hexagonal grid rings
    for (var ring = 1; ring <= 3; ring++) {
      final r = radius * (ring / 3);
      final ringPath = Path();
      for (var i = 0; i < sides; i++) {
        final angle = (-math.pi / 2) + (2 * math.pi * i / sides);
        final pt = Offset(center.dx + r * math.cos(angle), center.dy + r * math.sin(angle));
        if (i == 0) {
          ringPath.moveTo(pt.dx, pt.dy);
        } else {
          ringPath.lineTo(pt.dx, pt.dy);
        }
      }
      ringPath.close();
      canvas.drawPath(ringPath, gridPaint);
    }

    // Draw axis spokes + labels
    for (var i = 0; i < sides; i++) {
      final angle = (-math.pi / 2) + (2 * math.pi * i / sides);
      final outerPt = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      canvas.drawLine(center, outerPt, gridPaint);

      final labelRadius = radius + 20;
      final labelCenter = Offset(
        center.dx + labelRadius * math.cos(angle),
        center.dy + labelRadius * math.sin(angle),
      );
      final tp = TextPainter(
        text: TextSpan(
          text: axes[i].label,
          style: TextStyle(
            color: labelColor,
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(labelCenter.dx - tp.width / 2, labelCenter.dy - tp.height / 2),
      );
    }

    // Draw data polygon fill & glowing outline only when calibrated
    if (!showPolygon) return;

    final dataPath = Path();
    final vertexPoints = <Offset>[];
    for (var i = 0; i < sides; i++) {
      final angle = (-math.pi / 2) + (2 * math.pi * i / sides);
      final r = radius * axes[i].value.clamp(0.1, 1.0);
      final pt = Offset(center.dx + r * math.cos(angle), center.dy + r * math.sin(angle));
      vertexPoints.add(pt);
      if (i == 0) {
        dataPath.moveTo(pt.dx, pt.dy);
      } else {
        dataPath.lineTo(pt.dx, pt.dy);
      }
    }
    dataPath.close();

    final fillPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawPath(dataPath, fillPaint);
    canvas.drawPath(dataPath, strokePaint);

    // Draw glowing dots at each vertex
    final dotPaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.fill;
    for (final pt in vertexPoints) {
      canvas.drawCircle(pt, 3.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarChartPainter oldDelegate) {
    if (oldDelegate.primaryColor != primaryColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.labelColor != labelColor ||
        oldDelegate.showPolygon != showPolygon ||
        oldDelegate.axes.length != axes.length) {
      return true;
    }
    for (var i = 0; i < axes.length; i++) {
      if (oldDelegate.axes[i].label != axes[i].label ||
          oldDelegate.axes[i].value != axes[i].value) {
        return true;
      }
    }
    return false;
  }
}

/// Profile card listing user's bookmarked Opening & Ending theme songs.
class SavedOstFavoritesCard extends ConsumerWidget {
  const SavedOstFavoritesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tracks = ref.watch(favoriteThemesProvider);

    return GlassContainer(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Builder(
                builder: (context) {
                  final ostHeartColor = AppColors.adaptAccent(
                    context,
                    const Color(0xFFEC4899),
                  );
                  return Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: ostHeartColor.withValues(alpha: 0.16),
                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                        context,
                        compact: true,
                      ),
                    ),
                    child: Icon(
                      Symbols.favorite,
                      size: 20,
                      color: ostHeartColor,
                      fill: 1,
                    ),
                  );
                },
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saved OST Favorites (${tracks.length})',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Your bookmarked openings and endings from any anime',
                      style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (tracks.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              ),
              child: Row(
                children: [
                  Icon(Symbols.music_note, size: 18, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tap the heart icon on any Opening or Ending in an anime detail page to build your personal soundtrack list.',
                      style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            )
          else
            ...tracks.map((track) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.38),
                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.16),
                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        ),
                        child: Text(
                          track.type,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.songTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${track.artist} • ${track.animeTitle}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Play on YouTube',
                        icon: Icon(Symbols.play_circle, size: 19, color: colorScheme.primary),
                        onPressed: () async {
                          final q = Uri.encodeComponent('${track.songTitle} ${track.artist} anime');
                          await safeLaunchExternalUrl(
                            'https://www.youtube.com/results?search_query=$q',
                            context: context,
                          );
                        },
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Remove from favorites',
                        icon: Icon(Symbols.delete_outline, size: 17, color: colorScheme.onSurfaceVariant),
                        onPressed: () {
                          ref.read(favoriteThemesProvider.notifier).toggleFavorite(track);
                          InAppNotification.info(context, 'Removed "${track.songTitle}"');
                        },
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
