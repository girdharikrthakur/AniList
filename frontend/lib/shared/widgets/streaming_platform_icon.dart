import 'package:flutter/material.dart';

/// Custom geometric vector icon badge for streaming platforms with hover tooltips.
class StreamingPlatformIcon extends StatelessWidget {
  final String platform;
  final double size;

  const StreamingPlatformIcon({
    super.key,
    required this.platform,
    this.size = 18,
  });

  static _PlatformStyle _resolveStyle(String raw, ColorScheme cs) {
    final lower = raw.trim().toLowerCase();
    if (lower.contains('crunchyroll')) {
      return const _PlatformStyle(
        kind: _PlatformKind.crunchyroll,
        bg: Color(0xFFF47521),
        fg: Colors.white,
        label: 'Crunchyroll',
      );
    }
    if (lower.contains('netflix')) {
      return const _PlatformStyle(
        kind: _PlatformKind.netflix,
        bg: Color(0xFF141414),
        fg: Color(0xFFE50914),
        label: 'Netflix',
      );
    }
    if (lower.contains('prime') || lower.contains('amazon')) {
      return const _PlatformStyle(
        kind: _PlatformKind.primeVideo,
        bg: Color(0xFF00A8E1),
        fg: Colors.white,
        label: 'Prime Video',
      );
    }
    if (lower.contains('youtube')) {
      return const _PlatformStyle(
        kind: _PlatformKind.youtube,
        bg: Color(0xFFFF0000),
        fg: Colors.white,
        label: 'YouTube',
      );
    }
    if (lower.contains('disney')) {
      return const _PlatformStyle(
        kind: _PlatformKind.disney,
        bg: Color(0xFF113CCF),
        fg: Colors.white,
        label: 'Disney+',
      );
    }
    if (lower.contains('hulu')) {
      return const _PlatformStyle(
        kind: _PlatformKind.hulu,
        bg: Color(0xFF141A1C),
        fg: Color(0xFF1CE783),
        label: 'Hulu',
      );
    }
    if (lower.contains('hidive')) {
      return const _PlatformStyle(
        kind: _PlatformKind.hidive,
        bg: Color(0xFF00AEF0),
        fg: Colors.white,
        label: 'HIDIVE',
      );
    }
    if (lower.contains('bilibili')) {
      return const _PlatformStyle(
        kind: _PlatformKind.bilibili,
        bg: Color(0xFFFB7299),
        fg: Colors.white,
        label: 'Bilibili',
      );
    }
    if (lower.contains('muse')) {
      return const _PlatformStyle(
        kind: _PlatformKind.genericPlay,
        bg: Color(0xFFE11D48),
        fg: Colors.white,
        label: 'Muse',
      );
    }
    if (lower.contains('ani-one') || lower.contains('anione')) {
      return const _PlatformStyle(
        kind: _PlatformKind.genericPlay,
        bg: Color(0xFF2563EB),
        fg: Colors.white,
        label: 'Ani-One',
      );
    }
    if (lower.contains('oceanveil')) {
      return const _PlatformStyle(
        kind: _PlatformKind.genericPlay,
        bg: Color(0xFF0EA5E9),
        fg: Colors.white,
        label: 'OceanVeil',
      );
    }
    return _PlatformStyle(
      kind: _PlatformKind.genericPlay,
      bg: cs.primary.withValues(alpha: 0.16),
      fg: cs.primary,
      label: raw.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = _resolveStyle(platform, cs);
    final tooltipText = platform.trim().isNotEmpty ? platform.trim() : style.label;

    return Tooltip(
      message: tooltipText,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: style.bg,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(
            color: cs.outlineVariant.withValues(alpha: 0.35),
            width: 0.7,
          ),
        ),
        padding: EdgeInsets.all(size * 0.16),
        child: CustomPaint(
          painter: _StreamingGlyphPainter(
            kind: style.kind,
            foreground: style.fg,
          ),
        ),
      ),
    );
  }

  /// Resolves the concise display name for a streaming platform string.
  static String displayLabelFor(BuildContext context, String platform) {
    final cs = Theme.of(context).colorScheme;
    final style = _resolveStyle(platform, cs);
    if (style.label.isNotEmpty) return style.label;
    return platform.trim();
  }
}

/// Compact row of custom vector streaming platform icons with optional platform names and overflow count.
class StreamingPlatformIconStrip extends StatelessWidget {
  final List<String> platforms;
  final int maxVisible;
  final double iconSize;
  final bool showLabels;

  const StreamingPlatformIconStrip({
    super.key,
    required this.platforms,
    this.maxVisible = 3,
    this.iconSize = 18,
    this.showLabels = false,
  });

  @override
  Widget build(BuildContext context) {
    if (platforms.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final visible = platforms.take(maxVisible).toList();
    final overflow = platforms.length - visible.length;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < visible.length; i++) ...[
          if (i > 0) SizedBox(width: showLabels ? 6 : 4),
          if (showLabels)
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StreamingPlatformIcon(
                    platform: visible[i],
                    size: iconSize,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      StreamingPlatformIcon.displayLabelFor(context, visible[i]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            StreamingPlatformIcon(
              platform: visible[i],
              size: iconSize,
            ),
        ],
        if (overflow > 0) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: platforms.skip(maxVisible).join(', '),
            child: Container(
              height: iconSize,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(iconSize * 0.28),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.35),
                  width: 0.7,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                '+$overflow',
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

enum _PlatformKind {
  crunchyroll,
  netflix,
  primeVideo,
  youtube,
  disney,
  hulu,
  hidive,
  bilibili,
  genericPlay,
}

class _PlatformStyle {
  final _PlatformKind kind;
  final Color bg;
  final Color fg;
  final String label;

  const _PlatformStyle({
    required this.kind,
    required this.bg,
    required this.fg,
    required this.label,
  });
}

class _StreamingGlyphPainter extends CustomPainter {
  final _PlatformKind kind;
  final Color foreground;

  const _StreamingGlyphPainter({
    required this.kind,
    required this.foreground,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fillPaint = Paint()
      ..color = foreground
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final strokePaint = Paint()
      ..color = foreground
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.14).clamp(1.2, 2.2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    switch (kind) {
      case _PlatformKind.crunchyroll:
        // Geometric crescent & pupil ring inspired by Crunchyroll emblem.
        final center = Offset(w * 0.5, h * 0.52);
        final outer = Rect.fromCircle(center: center, radius: w * 0.44);
        final inner = Path()
          ..addArc(outer, 0.35, 5.1)
          ..arcTo(
            Rect.fromCircle(
              center: Offset(w * 0.58, h * 0.54),
              radius: w * 0.24,
            ),
            5.1,
            -5.1,
            false,
          )
          ..close();
        canvas.drawPath(inner, fillPaint);

      case _PlatformKind.netflix:
        // Geometric N-ribbon bars.
        final barW = w * 0.22;
        canvas.drawRect(Rect.fromLTWH(w * 0.14, h * 0.08, barW, h * 0.84), fillPaint);
        canvas.drawRect(Rect.fromLTWH(w * 0.64, h * 0.08, barW, h * 0.84), fillPaint);
        final diag = Path()
          ..moveTo(w * 0.14, h * 0.08)
          ..lineTo(w * 0.36, h * 0.08)
          ..lineTo(w * 0.86, h * 0.92)
          ..lineTo(w * 0.64, h * 0.92)
          ..close();
        canvas.drawPath(diag, fillPaint);

      case _PlatformKind.primeVideo:
        // Centered play glyph + curved smile arc.
        final play = Path()
          ..moveTo(w * 0.34, h * 0.14)
          ..lineTo(w * 0.76, h * 0.40)
          ..lineTo(w * 0.34, h * 0.66)
          ..close();
        canvas.drawPath(play, fillPaint);
        final smile = Path()
          ..moveTo(w * 0.16, h * 0.76)
          ..quadraticBezierTo(w * 0.50, h * 0.96, w * 0.84, h * 0.74);
        canvas.drawPath(smile, strokePaint);

      case _PlatformKind.youtube:
      case _PlatformKind.genericPlay:
        final tri = Path()
          ..moveTo(w * 0.28, h * 0.16)
          ..lineTo(w * 0.84, h * 0.50)
          ..lineTo(w * 0.28, h * 0.84)
          ..close();
        canvas.drawPath(tri, fillPaint);

      case _PlatformKind.disney:
        // Arch + stylized D pillar.
        final arch = Path()
          ..moveTo(w * 0.16, h * 0.56)
          ..quadraticBezierTo(w * 0.50, h * 0.04, w * 0.84, h * 0.50);
        canvas.drawPath(arch, strokePaint);
        final dLoop = Path()
          ..moveTo(w * 0.36, h * 0.36)
          ..lineTo(w * 0.36, h * 0.88)
          ..moveTo(w * 0.36, h * 0.42)
          ..cubicTo(w * 0.80, h * 0.36, w * 0.80, h * 0.90, w * 0.36, h * 0.86);
        canvas.drawPath(dLoop, strokePaint);

      case _PlatformKind.hulu:
        // Twin geometric lowercase-h pillars joined by bridge.
        final pillar = Path()
          ..moveTo(w * 0.24, h * 0.14)
          ..lineTo(w * 0.24, h * 0.86)
          ..moveTo(w * 0.24, h * 0.52)
          ..quadraticBezierTo(w * 0.50, h * 0.36, w * 0.74, h * 0.52)
          ..lineTo(w * 0.74, h * 0.86);
        canvas.drawPath(pillar, strokePaint);

      case _PlatformKind.hidive:
        // Geometric H bars + play cut.
        canvas.drawLine(Offset(w * 0.20, h * 0.16), Offset(w * 0.20, h * 0.84), strokePaint);
        canvas.drawLine(Offset(w * 0.80, h * 0.16), Offset(w * 0.80, h * 0.84), strokePaint);
        canvas.drawLine(Offset(w * 0.20, h * 0.50), Offset(w * 0.80, h * 0.50), strokePaint);

      case _PlatformKind.bilibili:
        // Retro TV antennas & rounded bezel + twin screen ticks.
        canvas.drawLine(Offset(w * 0.28, h * 0.10), Offset(w * 0.42, h * 0.26), strokePaint);
        canvas.drawLine(Offset(w * 0.72, h * 0.10), Offset(w * 0.58, h * 0.26), strokePaint);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.12, h * 0.26, w * 0.76, h * 0.60),
            Radius.circular(w * 0.14),
          ),
          strokePaint,
        );
        canvas.drawLine(Offset(w * 0.36, h * 0.48), Offset(w * 0.36, h * 0.62), strokePaint);
        canvas.drawLine(Offset(w * 0.64, h * 0.48), Offset(w * 0.64, h * 0.62), strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StreamingGlyphPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.foreground != foreground;
}
