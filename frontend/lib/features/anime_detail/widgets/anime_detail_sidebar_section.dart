import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AnimeDetailSidebarSection extends ConsumerWidget {
  final int animeId;
  final bool isDesktopSidebar;
  final bool includeAd;

  const AnimeDetailSidebarSection({
    super.key,
    required this.animeId,
    this.isDesktopSidebar = false,
    this.includeAd = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final recsAsync = ref.watch(animeDetailRecommendationsProvider(animeId));

    final showRecs = flags.isDetailSectionEnabled('recommendations');
    final socialLinks = flags.socialLinks.where((s) => s.enabled).take(6).toList();
    final showSocialLinks =
        flags.isDetailSectionEnabled('social_links') && socialLinks.isNotEmpty;
    final showAd = includeAd && flags.isDetailSidebarAdEnabled;
    final adPayload = flags.detailSidebarAdPayload;

    if (!showRecs && !showSocialLinks && !showAd) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Two-Column Hybrid Anime Recommendations
        if (showRecs) ...[
          _buildSectionHeader(
            context,
            icon: Symbols.recommend,
            title: 'Recommended For You',
            subtitle: 'Based on this title & your taste',
          ),
          const SizedBox(height: 10),
          recsAsync.when(
            loading: () => _buildRecsSkeleton(context),
            error: (_, _) => const SizedBox.shrink(),
            data: (recs) {
              if (recs.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: AppSurfaces.cardDecoration(context, radius: 12),
                  child: Text(
                    'Recommendations will appear as you explore more titles.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final crossAxisCount = isDesktopSidebar ? 2 : 3;
                  const spacing = 8.0;
                  final cardWidth = ((constraints.maxWidth -
                              (spacing * (crossAxisCount - 1))) /
                          crossAxisCount)
                      .clamp(84.0, 220.0);
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
                  final cardHeight = AnimeCard.computeHeight(
                    cardWidth: cardWidth,
                    textScale: textScale,
                    coverOnly: isDesktopSidebar,
                  );

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: recs.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: spacing,
                      mainAxisSpacing: spacing,
                      mainAxisExtent: cardHeight,
                    ),
                    itemBuilder: (context, index) {
                      final rec = recs[index];
                      final heroTag = 'detail_rec_${animeId}_${rec.id}';
                      return AnimeCard(
                        key: ValueKey<String>(heroTag),
                        anime: rec,
                        heroTag: heroTag,
                        cardWidth: cardWidth,
                        coverOnly: isDesktopSidebar,
                        showDetailsOnHover: isDesktopSidebar,
                        onTap: () {
                          ref
                              .read(analyticsServiceProvider)
                              .trackRecommendationClick(rec.id, rank: index + 1);
                          context.push(
                            AppRoutes.animeDetailRoute(rec.id),
                            extra: {'anime': rec, 'heroTag': heroTag},
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          ),
        ],

        // 2. Our Social Links (3x2 Compact Grid = 6 Slots)
        if (showSocialLinks) ...[
          if (showRecs) const SizedBox(height: 14),
          _buildSectionHeader(
            context,
            icon: Symbols.hub,
            title: 'Our Social Links',
            subtitle: 'Join the community',
          ),
          const SizedBox(height: 6),
          if (!isDesktopSidebar)
            Row(
              children: [
                for (var i = 0; i < socialLinks.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: _SocialLinkTile(
                      link: socialLinks[i],
                      compactSingleRow: true,
                    ),
                  ),
                ],
              ],
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: socialLinks.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
                mainAxisExtent: 54,
              ),
              itemBuilder: (context, index) => _SocialLinkTile(
                link: socialLinks[index],
                compactSingleRow: false,
              ),
            ),
        ],

        // 3. Sponsor / Ad Card below Social Links (hidden when pinned separately on desktop)
        if (showAd) ...[
          if (showRecs || showSocialLinks) const SizedBox(height: 14),
          _SidebarSponsorAdCard(
            payload: adPayload,
            compactHorizontal: !isDesktopSidebar,
          ),
        ],
      ],
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: colorScheme.primary),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 10.5,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRecsSkeleton(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = isDesktopSidebar ? 2 : 3;
        const spacing = 8.0;
        final cardW = ((constraints.maxWidth - (spacing * (cols - 1))) / cols)
            .clamp(84.0, 220.0);
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: List.generate(
            isDesktopSidebar ? 4 : 6,
            (_) => isDesktopSidebar
                ? ShimmerBox(
                    width: cardW,
                    height: cardW * 1.5,
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                  )
                : ShimmerAnimeCard(width: cardW),
          ),
        );
      },
    );
  }
}

enum _SocialBrandKind {
  discord,
  x,
  youtube,
  instagram,
  reddit,
  telegram,
  tiktok,
  facebook,
  twitch,
  music,
  film,
  globe,
}

class _SocialBrandStyle {
  final _SocialBrandKind kind;
  final Color backgroundColor;
  final Color accentColor;
  final Gradient? gradient;

  Color get foregroundColor => Colors.white;

  const _SocialBrandStyle({
    required this.kind,
    required this.backgroundColor,
    required this.accentColor,
    this.gradient,
  });

  static _SocialBrandStyle resolve(
    String iconKey, {
    required Color fallbackColor,
  }) {
    switch (iconKey.toLowerCase()) {
      case 'discord':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.discord,
          backgroundColor: Color(0xFF5865F2),
          accentColor: Color(0xFF5865F2),
        );
      case 'x':
      case 'twitter':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.x,
          backgroundColor: Color(0xFF000000),
          accentColor: Color(0xFF1E293B),
        );
      case 'youtube':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.youtube,
          backgroundColor: Color(0xFFFF0000),
          accentColor: Color(0xFFFF0000),
        );
      case 'instagram':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.instagram,
          backgroundColor: Color(0xFFE1306C),
          accentColor: Color(0xFFE1306C),
          gradient: LinearGradient(
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
            colors: [
              Color(0xFFF58529),
              Color(0xFFDD2A7B),
              Color(0xFF8134AF),
              Color(0xFF515BD4),
            ],
          ),
        );
      case 'reddit':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.reddit,
          backgroundColor: Color(0xFFFF4500),
          accentColor: Color(0xFFFF4500),
        );
      case 'telegram':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.telegram,
          backgroundColor: Color(0xFF26A5E4),
          accentColor: Color(0xFF26A5E4),
        );
      case 'tiktok':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.tiktok,
          backgroundColor: Color(0xFF010101),
          accentColor: Color(0xFFFE2C55),
        );
      case 'facebook':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.facebook,
          backgroundColor: Color(0xFF1877F2),
          accentColor: Color(0xFF1877F2),
        );
      case 'twitch':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.twitch,
          backgroundColor: Color(0xFF9146FF),
          accentColor: Color(0xFF9146FF),
        );
      case 'music':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.music,
          backgroundColor: Color(0xFF1DB954),
          accentColor: Color(0xFF1DB954),
        );
      case 'film':
        return const _SocialBrandStyle(
          kind: _SocialBrandKind.film,
          backgroundColor: Color(0xFFEA580C),
          accentColor: Color(0xFFEA580C),
        );
      default:
        return _SocialBrandStyle(
          kind: _SocialBrandKind.globe,
          backgroundColor: fallbackColor,
          accentColor: fallbackColor,
        );
    }
  }
}

class _SocialBrandLogoPainter extends CustomPainter {
  final _SocialBrandKind kind;
  final Color iconColor;

  const _SocialBrandLogoPainter({
    required this.kind,
    required this.iconColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final fillPaint = Paint()
      ..color = iconColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final strokePaint = Paint()
      ..color = iconColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.095
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    switch (kind) {
      case _SocialBrandKind.discord:
        // Stylized Discord controller silhouette with cutout eyes
        final body = Path()
          ..moveTo(s * 0.25, s * 0.28)
          ..quadraticBezierTo(s * 0.50, s * 0.23, s * 0.75, s * 0.28)
          ..quadraticBezierTo(s * 0.88, s * 0.48, s * 0.85, s * 0.72)
          ..quadraticBezierTo(s * 0.72, s * 0.79, s * 0.62, s * 0.76)
          ..lineTo(s * 0.57, s * 0.68)
          ..quadraticBezierTo(s * 0.50, s * 0.70, s * 0.43, s * 0.68)
          ..lineTo(s * 0.38, s * 0.76)
          ..quadraticBezierTo(s * 0.28, s * 0.79, s * 0.15, s * 0.72)
          ..quadraticBezierTo(s * 0.12, s * 0.48, s * 0.25, s * 0.28)
          ..close();
        canvas.drawPath(body, fillPaint);
        final eyePaint = Paint()
          ..color = const Color(0xFF5865F2)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;
        canvas.drawCircle(Offset(s * 0.38, s * 0.52), s * 0.075, eyePaint);
        canvas.drawCircle(Offset(s * 0.62, s * 0.52), s * 0.075, eyePaint);

      case _SocialBrandKind.x:
        canvas.drawLine(
          Offset(s * 0.22, s * 0.20),
          Offset(s * 0.78, s * 0.80),
          strokePaint..strokeWidth = s * 0.11,
        );
        canvas.drawLine(
          Offset(s * 0.78, s * 0.20),
          Offset(s * 0.22, s * 0.80),
          strokePaint..strokeWidth = s * 0.11,
        );

      case _SocialBrandKind.youtube:
        final pill = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.10, s * 0.21, s * 0.80, s * 0.58),
          Radius.circular(s * 0.16),
        );
        canvas.drawRRect(pill, fillPaint);
        final play = Path()
          ..moveTo(s * 0.42, s * 0.37)
          ..lineTo(s * 0.66, s * 0.50)
          ..lineTo(s * 0.42, s * 0.63)
          ..close();
        canvas.drawPath(
          play,
          Paint()
            ..color = const Color(0xFFFF0000)
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );

      case _SocialBrandKind.instagram:
        final frame = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.16, s * 0.16, s * 0.68, s * 0.68),
          Radius.circular(s * 0.20),
        );
        canvas.drawRRect(frame, strokePaint..strokeWidth = s * 0.09);
        canvas.drawCircle(
          Offset(s * 0.50, s * 0.50),
          s * 0.16,
          strokePaint..strokeWidth = s * 0.09,
        );
        canvas.drawCircle(Offset(s * 0.69, s * 0.31), s * 0.05, fillPaint);

      case _SocialBrandKind.reddit:
        // Snoo head, ears & curved antenna
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(s * 0.50, s * 0.59),
            width: s * 0.66,
            height: s * 0.44,
          ),
          fillPaint,
        );
        canvas.drawCircle(Offset(s * 0.21, s * 0.49), s * 0.075, fillPaint);
        canvas.drawCircle(Offset(s * 0.79, s * 0.49), s * 0.075, fillPaint);
        final antenna = Path()
          ..moveTo(s * 0.50, s * 0.37)
          ..lineTo(s * 0.56, s * 0.20)
          ..lineTo(s * 0.71, s * 0.24);
        canvas.drawPath(antenna, strokePaint..strokeWidth = s * 0.075);
        canvas.drawCircle(Offset(s * 0.74, s * 0.25), s * 0.06, fillPaint);
        final faceAccent = Paint()
          ..color = const Color(0xFFFF4500)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true;
        canvas.drawCircle(Offset(s * 0.38, s * 0.57), s * 0.055, faceAccent);
        canvas.drawCircle(Offset(s * 0.62, s * 0.57), s * 0.055, faceAccent);

      case _SocialBrandKind.telegram:
        final plane = Path()
          ..moveTo(s * 0.85, s * 0.19)
          ..lineTo(s * 0.13, s * 0.48)
          ..lineTo(s * 0.41, s * 0.58)
          ..lineTo(s * 0.73, s * 0.32)
          ..lineTo(s * 0.49, s * 0.62)
          ..lineTo(s * 0.69, s * 0.80)
          ..close();
        canvas.drawPath(plane, fillPaint);

      case _SocialBrandKind.tiktok:
        void drawNote(Offset offset, Color color) {
          final p = Path()
            ..moveTo(offset.dx + s * 0.56, offset.dy + s * 0.18)
            ..lineTo(offset.dx + s * 0.56, offset.dy + s * 0.63)
            ..arcToPoint(
              Offset(offset.dx + s * 0.26, offset.dy + s * 0.63),
              radius: Radius.circular(s * 0.16),
              clockwise: true,
            )
            ..arcToPoint(
              Offset(offset.dx + s * 0.44, offset.dy + s * 0.48),
              radius: Radius.circular(s * 0.15),
              clockwise: true,
            );
          canvas.drawPath(
            p,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = s * 0.10
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..isAntiAlias = true,
          );
          final hook = Path()
            ..moveTo(offset.dx + s * 0.56, offset.dy + s * 0.19)
            ..quadraticBezierTo(
              offset.dx + s * 0.62,
              offset.dy + s * 0.35,
              offset.dx + s * 0.77,
              offset.dy + s * 0.35,
            );
          canvas.drawPath(
            hook,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = s * 0.10
              ..strokeCap = StrokeCap.round
              ..isAntiAlias = true,
          );
        }
        drawNote(Offset(-s * 0.03, -s * 0.02), const Color(0xFF25F4EE));
        drawNote(Offset(s * 0.03, s * 0.02), const Color(0xFFFE2C55));
        drawNote(Offset.zero, iconColor);

      case _SocialBrandKind.facebook:
        final fPath = Path()
          ..moveTo(s * 0.66, s * 0.18)
          ..lineTo(s * 0.56, s * 0.18)
          ..quadraticBezierTo(s * 0.45, s * 0.18, s * 0.45, s * 0.30)
          ..lineTo(s * 0.45, s * 0.82);
        canvas.drawPath(fPath, strokePaint..strokeWidth = s * 0.12);
        canvas.drawLine(
          Offset(s * 0.34, s * 0.47),
          Offset(s * 0.63, s * 0.47),
          strokePaint..strokeWidth = s * 0.11,
        );

      case _SocialBrandKind.twitch:
        final bubble = Path()
          ..moveTo(s * 0.22, s * 0.18)
          ..lineTo(s * 0.82, s * 0.18)
          ..lineTo(s * 0.82, s * 0.60)
          ..lineTo(s * 0.67, s * 0.74)
          ..lineTo(s * 0.50, s * 0.74)
          ..lineTo(s * 0.36, s * 0.84)
          ..lineTo(s * 0.36, s * 0.74)
          ..lineTo(s * 0.22, s * 0.74)
          ..close();
        canvas.drawPath(bubble, fillPaint);
        final eye = Paint()
          ..color = const Color(0xFF9146FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.095
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true;
        canvas.drawLine(Offset(s * 0.46, s * 0.34), Offset(s * 0.46, s * 0.50), eye);
        canvas.drawLine(Offset(s * 0.65, s * 0.34), Offset(s * 0.65, s * 0.50), eye);

      case _SocialBrandKind.music:
        for (final idx in [0, 1, 2]) {
          final dy = s * (0.34 + idx * 0.15);
          final span = s * (0.54 - idx * 0.08);
          final startX = (s - span) * 0.5;
          final wave = Path()
            ..moveTo(startX, dy + s * 0.03)
            ..quadraticBezierTo(s * 0.50, dy - s * 0.07, startX + span, dy + s * 0.04);
          canvas.drawPath(wave, strokePaint..strokeWidth = s * (0.095 - idx * 0.01));
        }

      case _SocialBrandKind.film:
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.18, s * 0.22, s * 0.64, s * 0.56),
          Radius.circular(s * 0.10),
        );
        canvas.drawRRect(rect, strokePaint..strokeWidth = s * 0.085);
        final play = Path()
          ..moveTo(s * 0.44, s * 0.38)
          ..lineTo(s * 0.64, s * 0.50)
          ..lineTo(s * 0.44, s * 0.62)
          ..close();
        canvas.drawPath(play, fillPaint);

      case _SocialBrandKind.globe:
        canvas.drawCircle(
          Offset(s * 0.50, s * 0.50),
          s * 0.32,
          strokePaint..strokeWidth = s * 0.085,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(s * 0.50, s * 0.50),
            width: s * 0.30,
            height: s * 0.64,
          ),
          strokePaint..strokeWidth = s * 0.075,
        );
        canvas.drawLine(
          Offset(s * 0.18, s * 0.50),
          Offset(s * 0.82, s * 0.50),
          strokePaint..strokeWidth = s * 0.075,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _SocialBrandLogoPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.iconColor != iconColor;
}

/// Fixed sponsor/ad card widget driven by [featureFlagsProvider], used either
/// inline on mobile or pinned at the bottom-right corner on desktop.
class AnimeDetailSponsorAdCard extends ConsumerWidget {
  const AnimeDetailSponsorAdCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(featureFlagsProvider);
    if (!flags.isDetailSidebarAdEnabled) {
      return const SizedBox.shrink();
    }
    return _SidebarSponsorAdCard(
      payload: flags.detailSidebarAdPayload,
      compactHorizontal: false,
    );
  }
}

class _SidebarSponsorAdCard extends StatelessWidget {
  final Map<String, dynamic>? payload;
  final bool compactHorizontal;

  const _SidebarSponsorAdCard({
    this.payload,
    this.compactHorizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final title = (payload?['title'] as String?)?.trim().isNotEmpty == true
        ? payload!['title'] as String
        : 'AniTrack Supporter Pro';
    final subtitle = (payload?['subtitle'] as String?)?.trim().isNotEmpty == true
        ? payload!['subtitle'] as String
        : 'Unlock custom workspace themes, priority sync alerts, and community perks.';
    final imageUrl = resolveAdImageUrl(
      payload?['image_url'] as String?,
      fallbackUrl:
          'https://images.unsplash.com/photo-1578632767115-351597cf2477?w=800&auto=format&fit=crop&q=80',
    );
    final actionLabel = (payload?['action_label'] as String?)?.trim().isNotEmpty == true
        ? payload!['action_label'] as String
        : 'Explore Perks';
    final actionUrl = (payload?['action_url'] as String?)?.trim().isNotEmpty == true
        ? payload!['action_url'] as String
        : 'https://github.com';
    final badgeLabel = (payload?['badge_label'] as String?)?.trim().isNotEmpty == true
        ? payload!['badge_label'] as String
        : 'Sponsored';

    return LayoutBuilder(
      builder: (context, constraints) {
        if (compactHorizontal && constraints.maxWidth >= 240) {
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: AppSurfaces.cardDecoration(context),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                    context,
                    compact: true,
                  ),
                  child: SizedBox(
                    width: 84,
                    height: 84,
                    child: AniNetworkImage(
                      imageUrl: imageUrl,
                      memCacheWidth: 640,
                      fit: BoxFit.cover,
                      placeholder: Container(color: colorScheme.surfaceContainerHighest),
                      errorWidget: Container(
                        color: colorScheme.surfaceContainerHighest,
                        child: Icon(Symbols.campaign, color: colorScheme.primary),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.14),
                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                        ),
                        child: Text(
                          badgeLabel.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w800,
                            fontSize: 9.5,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 8),
                      AniButton.tonal(
                        size: AniButtonSize.small,
                        icon: Symbols.open_in_new,
                        label: actionLabel,
                        onPressed: () => safeLaunchExternalUrl(actionUrl, context: context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: AppSurfaces.cardDecoration(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 8,
                    child: AniNetworkImage(
                      imageUrl: imageUrl,
                      memCacheWidth: 640,
                      fit: BoxFit.cover,
                      placeholder: Container(color: colorScheme.surfaceContainerHighest),
                      errorWidget: Container(
                        color: colorScheme.surfaceContainerHighest,
                        child: Icon(Symbols.campaign, size: 32, color: colorScheme.primary),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                      ),
                      child: Text(
                        badgeLabel.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AniButton.primary(
                      isFullWidth: true,
                      size: AniButtonSize.small,
                      icon: Symbols.open_in_new,
                      label: actionLabel,
                      onPressed: () => safeLaunchExternalUrl(actionUrl, context: context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Brand-colored rounded-square social link tile rendered as a single row on
/// mobile/collapsed layouts and in a 3x2 grid in the desktop sidebar.
class _SocialLinkTile extends StatelessWidget {
  final SocialLinkConfig link;
  final bool compactSingleRow;

  const _SocialLinkTile({
    required this.link,
    required this.compactSingleRow,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasUrl = link.url.isNotEmpty;
    final brand = _SocialBrandStyle.resolve(
      link.icon,
      fallbackColor: theme.colorScheme.primary,
    );
    final cardRadius = compactSingleRow
        ? AniSurfaceStyle.panelRadiusOf(context)
        : AniSurfaceStyle.cardRadiusOf(context);
    final badgeSize = compactSingleRow ? 24.0 : 26.0;
    final badgeRadius = AniSurfaceStyle.mediaRadiusOf(context, compact: true);
    final logoSize = compactSingleRow ? 14.0 : 15.0;

    return Tooltip(
      message: link.name,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(cardRadius),
          onTap: hasUrl
              ? () => safeLaunchExternalUrl(
                    link.url,
                    context: context,
                    failureMessage: 'Could not open ${link.name}.',
                  )
              : null,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compactSingleRow ? 2 : 4,
              vertical: compactSingleRow ? 4 : 4,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: badgeSize,
                  height: badgeSize,
                  decoration: BoxDecoration(
                    color: brand.gradient == null ? brand.backgroundColor : null,
                    gradient: brand.gradient,
                    borderRadius: BorderRadius.circular(badgeRadius),
                    border: brand.backgroundColor == const Color(0xFF000000) ||
                            brand.backgroundColor == const Color(0xFF010101)
                        ? Border.all(
                            color: Colors.white.withValues(alpha: isDark ? 0.20 : 0.08),
                            width: 0.8,
                          )
                        : null,
                  ),
                  child: Center(
                    child: CustomPaint(
                      size: Size(logoSize, logoSize),
                      painter: _SocialBrandLogoPainter(
                        kind: brand.kind,
                        iconColor: brand.foregroundColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                if (compactSingleRow)
                  SizedBox(
                    height: 12,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        link.name,
                        maxLines: 1,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 9.5,
                        ),
                      ),
                    ),
                  )
                else
                  Text(
                    link.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 10.0,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
