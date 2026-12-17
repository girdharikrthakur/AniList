import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Minimalist geometric Goblin crest icon (no star shapes, dynamic color).
class GoblinCrestIcon extends StatelessWidget {
  final double size;
  final Color? color;
  final bool filled;

  const GoblinCrestIcon({
    super.key,
    this.size = 22,
    this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoblinCrestPainter(color: resolved, filled: filled),
      ),
    );
  }
}

class _GoblinCrestPainter extends CustomPainter {
  final Color color;
  final bool filled;

  const _GoblinCrestPainter({required this.color, required this.filled});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.075).clamp(1.3, 2.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(w * 0.16, h * 0.34)
      ..lineTo(w * 0.34, h * 0.42)
      ..lineTo(w * 0.50, h * 0.21)
      ..lineTo(w * 0.66, h * 0.42)
      ..lineTo(w * 0.84, h * 0.34)
      ..lineTo(w * 0.77, h * 0.65)
      ..lineTo(w * 0.50, h * 0.84)
      ..lineTo(w * 0.23, h * 0.65)
      ..close();

    if (filled) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.22)
          ..style = PaintingStyle.fill,
      );
    }
    canvas.drawPath(path, stroke);

    // Expressive angled minimalist eyes & smirk
    canvas.drawLine(Offset(w * 0.36, h * 0.54), Offset(w * 0.44, h * 0.59), stroke);
    canvas.drawLine(Offset(w * 0.64, h * 0.54), Offset(w * 0.56, h * 0.59), stroke);
    canvas.drawLine(Offset(w * 0.42, h * 0.70), Offset(w * 0.58, h * 0.70), stroke);
  }

  @override
  bool shouldRepaint(covariant _GoblinCrestPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.filled != filled;
}

/// Minimalist 3-node red-yarn conspiracy network icon (no star shapes).
class GoblinConspiracyIcon extends StatelessWidget {
  final double size;
  final Color? color;
  final bool filled;

  const GoblinConspiracyIcon({
    super.key,
    this.size = 22,
    this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoblinConspiracyPainter(color: resolved, filled: filled),
      ),
    );
  }
}

class _GoblinConspiracyPainter extends CustomPainter {
  final Color color;
  final bool filled;

  const _GoblinConspiracyPainter({required this.color, required this.filled});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final sw = (w * 0.075).clamp(1.3, 2.0);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final a = Offset(w * 0.25, h * 0.28);
    final b = Offset(w * 0.76, h * 0.32);
    final c = Offset(w * 0.48, h * 0.76);
    final r = w * 0.11;

    canvas.drawLine(a, b, stroke);
    canvas.drawLine(a, c, stroke);
    canvas.drawLine(b, c, stroke);

    for (final center in [a, b, c]) {
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = filled ? color.withValues(alpha: 0.28) : Colors.transparent
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(center, r, stroke);
    }
    canvas.drawCircle(c, w * 0.035, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _GoblinConspiracyPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.filled != filled;
}

/// Supported custom Goblin Kin, Weapons, and Hoard vector icons for tabs.
class GoblinTabIcon extends StatelessWidget {
  final String iconKey;
  final double size;
  final Color? color;

  const GoblinTabIcon({
    super.key,
    required this.iconKey,
    this.size = 18,
    this.color,
  });

  static const Set<String> customVectorKeys = {
    'goblin',
    'hobgoblin',
    'goblin_king',
    'bugbear',
    'goblin_shaman',
    'goblin_tinker',
    'goblin_scout',
    'goblin_berserker',
    'scimitar',
    'twin_daggers',
    'spiked_club',
    'cleaver',
    'totem_staff',
    'goblin_bomb',
    'shortbow',
    'crossbow',
    'war_horn',
    'buckler',
    'spear',
    'iron_crown',
    'potion_flask',
    'treasure_chest',
    'loot_pouch',
    'dungeon_torch',
    'skeleton_key',
    'goblin_banner',
    'campfire',
  };

  @override
  Widget build(BuildContext context) {
    final resolved = color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    switch (iconKey) {
      case 'flame':
        return Icon(Symbols.local_fire_department, size: size, color: resolved);
      case 'compass':
        return Icon(Symbols.explore, size: size, color: resolved);
      case 'bolt':
        return Icon(Symbols.bolt, size: size, color: resolved);
      case 'bookmark':
        return Icon(Symbols.bookmark, size: size, color: resolved);
      case 'layers':
        return Icon(Symbols.layers, size: size, color: resolved);
      case 'conspiracy_web':
        return GoblinConspiracyIcon(size: size, color: resolved);
      case 'crest':
        return GoblinCrestIcon(size: size, color: resolved);
      default:
        if (customVectorKeys.contains(iconKey)) {
          return SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _GoblinTabVectorPainter(iconKey: iconKey, color: resolved),
            ),
          );
        }
        return GoblinCrestIcon(size: size, color: resolved);
    }
  }
}

class _GoblinTabVectorPainter extends CustomPainter {
  final String iconKey;
  final Color color;

  const _GoblinTabVectorPainter({required this.iconKey, required this.color});

  Offset _o(Size s, double x, double y) =>
      Offset(s.width * (x / 24.0), s.height * (y / 24.0));

  double _sx(Size s, double v) => s.width * (v / 24.0);

  void _line(Canvas c, Size s, Paint p, double x1, double y1, double x2, double y2) {
    c.drawLine(_o(s, x1, y1), _o(s, x2, y2), p);
  }

  void _poly(
    Canvas c,
    Size s,
    Paint p,
    List<(double, double)> pts, {
    bool close = false,
  }) {
    if (pts.isEmpty) return;
    final path = Path()..moveTo(_sx(s, pts.first.$1), _sx(s, pts.first.$2));
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(_sx(s, pts[i].$1), _sx(s, pts[i].$2));
    }
    if (close) path.close();
    c.drawPath(path, p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sw = (size.width * 0.075).clamp(1.25, 2.0);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final dotFill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (iconKey) {
      case 'goblin':
        final p = Path()
          ..moveTo(_sx(size, 7), _sx(size, 9))
          ..lineTo(_sx(size, 2), _sx(size, 6.5))
          ..lineTo(_sx(size, 5.5), _sx(size, 11.5))
          ..cubicTo(
            _sx(size, 5.2),
            _sx(size, 14.8),
            _sx(size, 7.6),
            _sx(size, 18.8),
            _sx(size, 12),
            _sx(size, 20),
          )
          ..cubicTo(
            _sx(size, 16.4),
            _sx(size, 18.8),
            _sx(size, 18.8),
            _sx(size, 14.8),
            _sx(size, 18.5),
            _sx(size, 11.5),
          )
          ..lineTo(_sx(size, 22), _sx(size, 6.5))
          ..lineTo(_sx(size, 17), _sx(size, 9))
          ..cubicTo(
            _sx(size, 15.6),
            _sx(size, 7.4),
            _sx(size, 13.9),
            _sx(size, 6.6),
            _sx(size, 12),
            _sx(size, 6.6),
          )
          ..cubicTo(
            _sx(size, 10.1),
            _sx(size, 6.6),
            _sx(size, 8.4),
            _sx(size, 7.4),
            _sx(size, 7),
            _sx(size, 9),
          )
          ..close();
        canvas.drawPath(p, stroke);
        _line(canvas, size, stroke, 8.5, 12, 10.4, 13);
        _line(canvas, size, stroke, 15.5, 12, 13.6, 13);
        _poly(canvas, size, stroke, [(9.5, 16.2), (12, 16.9), (14.5, 16.2)]);
        break;

      case 'hobgoblin':
        _poly(
          canvas,
          size,
          stroke,
          [
            (5, 7),
            (3.5, 3.5),
            (7.5, 5.5),
            (16.5, 5.5),
            (20.5, 3.5),
            (19, 7),
            (19, 15.5),
            (15.5, 20),
            (8.5, 20),
            (5, 15.5),
          ],
          close: true,
        );
        _line(canvas, size, stroke, 7.5, 10.5, 16.5, 10.5);
        _line(canvas, size, stroke, 12, 10.5, 12, 17.5);
        _line(canvas, size, stroke, 9, 13.5, 10.5, 13.5);
        _line(canvas, size, stroke, 13.5, 13.5, 15, 13.5);
        break;

      case 'goblin_king':
        _poly(canvas, size, stroke, [
          (5.5, 9.5),
          (7, 4.2),
          (10, 7.2),
          (12, 3.2),
          (14, 7.2),
          (17, 4.2),
          (18.5, 9.5),
        ]);
        final kFace = Path()
          ..moveTo(_sx(size, 5.5), _sx(size, 9.5))
          ..lineTo(_sx(size, 2.2), _sx(size, 8.2))
          ..lineTo(_sx(size, 5), _sx(size, 12.2))
          ..cubicTo(
            _sx(size, 5.2),
            _sx(size, 16),
            _sx(size, 8),
            _sx(size, 19.3),
            _sx(size, 12),
            _sx(size, 20.4),
          )
          ..cubicTo(
            _sx(size, 16),
            _sx(size, 19.3),
            _sx(size, 18.8),
            _sx(size, 16),
            _sx(size, 19),
            _sx(size, 12.2),
          )
          ..lineTo(_sx(size, 21.8), _sx(size, 8.2))
          ..lineTo(_sx(size, 18.5), _sx(size, 9.5))
          ..close();
        canvas.drawPath(kFace, stroke);
        _line(canvas, size, stroke, 8.8, 13.2, 10.6, 14);
        _line(canvas, size, stroke, 15.2, 13.2, 13.4, 14);
        _line(canvas, size, stroke, 9.8, 17.2, 14.2, 17.2);
        break;

      case 'bugbear':
        final bb = Path()
          ..moveTo(_sx(size, 5), _sx(size, 10.5))
          ..lineTo(_sx(size, 3), _sx(size, 8))
          ..lineTo(_sx(size, 5.8), _sx(size, 7.5))
          ..lineTo(_sx(size, 7), _sx(size, 5.2))
          ..lineTo(_sx(size, 9.5), _sx(size, 6))
          ..lineTo(_sx(size, 12), _sx(size, 4.5))
          ..lineTo(_sx(size, 14.5), _sx(size, 6))
          ..lineTo(_sx(size, 17), _sx(size, 5.2))
          ..lineTo(_sx(size, 18.2), _sx(size, 7.5))
          ..lineTo(_sx(size, 21), _sx(size, 8))
          ..lineTo(_sx(size, 19), _sx(size, 10.5))
          ..cubicTo(
            _sx(size, 19.5),
            _sx(size, 15),
            _sx(size, 17),
            _sx(size, 19.2),
            _sx(size, 12),
            _sx(size, 20),
          )
          ..cubicTo(
            _sx(size, 7),
            _sx(size, 19.2),
            _sx(size, 4.5),
            _sx(size, 15),
            _sx(size, 5),
            _sx(size, 10.5),
          )
          ..close();
        canvas.drawPath(bb, stroke);
        _line(canvas, size, stroke, 7.5, 10.5, 10.5, 10.5);
        _line(canvas, size, stroke, 13.5, 10.5, 16.5, 10.5);
        _line(canvas, size, stroke, 8, 17.4, 9, 14);
        _line(canvas, size, stroke, 16, 17.4, 15, 14);
        _line(canvas, size, stroke, 10.2, 16.5, 13.8, 16.5);
        break;

      case 'goblin_shaman':
        final sh = Path()
          ..moveTo(_sx(size, 6), _sx(size, 7.5))
          ..lineTo(_sx(size, 4.2), _sx(size, 3.2))
          ..lineTo(_sx(size, 9.5), _sx(size, 6.2))
          ..lineTo(_sx(size, 14.5), _sx(size, 6.2))
          ..lineTo(_sx(size, 19.8), _sx(size, 3.2))
          ..lineTo(_sx(size, 18), _sx(size, 7.5))
          ..lineTo(_sx(size, 19), _sx(size, 13))
          ..lineTo(_sx(size, 15.8), _sx(size, 16.5))
          ..lineTo(_sx(size, 14.5), _sx(size, 19.8))
          ..lineTo(_sx(size, 9.5), _sx(size, 19.8))
          ..lineTo(_sx(size, 8.2), _sx(size, 16.5))
          ..lineTo(_sx(size, 5), _sx(size, 13))
          ..close();
        canvas.drawPath(sh, stroke);
        canvas.drawCircle(_o(size, 9.2, 11.5), _sx(size, 1.4), stroke);
        canvas.drawCircle(_o(size, 14.8, 11.5), _sx(size, 1.4), stroke);
        canvas.drawCircle(_o(size, 12, 8.2), _sx(size, 0.9), dotFill);
        _line(canvas, size, stroke, 12, 16.5, 12, 19.5);
        break;

      case 'goblin_tinker':
        _poly(canvas, size, stroke, [(5, 9.5), (2.2, 8), (4.5, 11.8)]);
        _poly(canvas, size, stroke, [(19, 9.5), (21.8, 8), (19.5, 11.8)]);
        _poly(canvas, size, stroke, [(6, 10), (7.5, 5.2), (12, 4), (16.5, 5.2), (18, 10)]);
        canvas.drawCircle(_o(size, 8.5, 12.5), _sx(size, 3.2), stroke);
        canvas.drawCircle(_o(size, 15.5, 12.5), _sx(size, 3.2), stroke);
        _line(canvas, size, stroke, 11.7, 12.2, 12.3, 12.2);
        _poly(canvas, size, stroke, [(6.8, 16.2), (9.5, 19.2), (12, 20), (14.5, 19.2), (17.2, 16.2)]);
        break;

      case 'goblin_scout':
        _poly(
          canvas,
          size,
          stroke,
          [(12, 3), (4.5, 12), (6.2, 19.5), (17.8, 19.5), (19.5, 12)],
          close: true,
        );
        _poly(canvas, size, stroke, [(4.8, 11), (2.2, 9.5), (5.5, 9)]);
        _poly(canvas, size, stroke, [(19.2, 11), (21.8, 9.5), (18.5, 9)]);
        _line(canvas, size, stroke, 8, 13.5, 10.5, 13.5);
        _line(canvas, size, stroke, 13.5, 13.5, 16, 13.5);
        _poly(canvas, size, stroke, [(9.2, 17), (12, 15.5), (14.8, 17)]);
        break;

      case 'goblin_berserker':
        _poly(
          canvas,
          size,
          stroke,
          [
            (4.5, 6.5),
            (2.5, 3.5),
            (7.5, 5.2),
            (12, 3.5),
            (16.5, 5.2),
            (21.5, 3.5),
            (19.5, 6.5),
            (17.5, 14),
            (12, 17.5),
            (6.5, 14),
          ],
          close: true,
        );
        _line(canvas, size, stroke, 8.5, 9.5, 10.5, 11);
        _line(canvas, size, stroke, 15.5, 9.5, 13.5, 11);
        _line(canvas, size, stroke, 15, 7.5, 12.5, 13.5);
        _poly(canvas, size, stroke, [(3.5, 19.5), (7, 16.5), (12, 20), (17, 16.5), (20.5, 19.5)]);
        break;

      case 'scimitar':
        final sci = Path()
          ..moveTo(_sx(size, 19.5), _sx(size, 3.2))
          ..cubicTo(
            _sx(size, 14.8),
            _sx(size, 4.2),
            _sx(size, 11),
            _sx(size, 7.2),
            _sx(size, 8.2),
            _sx(size, 12.2),
          )
          ..lineTo(_sx(size, 11.5), _sx(size, 15.5))
          ..cubicTo(
            _sx(size, 15.8),
            _sx(size, 13),
            _sx(size, 18.8),
            _sx(size, 9.2),
            _sx(size, 19.5),
            _sx(size, 3.2),
          )
          ..close();
        canvas.drawPath(sci, stroke);
        _poly(canvas, size, stroke, [(12, 6.8), (13.6, 7.8), (13.1, 9.5)]);
        _line(canvas, size, stroke, 6.8, 11.2, 12.8, 17.2);
        _line(canvas, size, stroke, 9, 14.5, 5, 18.5);
        canvas.drawCircle(_o(size, 4.2, 19.3), _sx(size, 1.3), stroke);
        break;

      case 'twin_daggers':
        _line(canvas, size, stroke, 4.2, 4, 14.5, 14.3);
        _poly(canvas, size, stroke, [(4.2, 4), (6.2, 8.8), (8.8, 6.2)], close: true);
        _line(canvas, size, stroke, 12.5, 15.8, 16.2, 12.1);
        _line(canvas, size, stroke, 15, 14.8, 18.8, 18.6);
        _line(canvas, size, stroke, 19.8, 4, 9.5, 14.3);
        _poly(canvas, size, stroke, [(19.8, 4), (15.2, 6.2), (17.8, 8.8)], close: true);
        _line(canvas, size, stroke, 11.5, 15.8, 7.8, 12.1);
        _line(canvas, size, stroke, 9, 14.8, 5.2, 18.6);
        canvas.drawCircle(_o(size, 12, 19.8), _sx(size, 1.1), dotFill);
        break;

      case 'spiked_club':
        _poly(
          canvas,
          size,
          stroke,
          [
            (4.5, 19.5),
            (8.5, 15.5),
            (15, 5.8),
            (17.5, 4.2),
            (19.6, 5.4),
            (20.2, 7.8),
            (19, 10),
            (9.2, 16.2),
            (5.5, 20),
          ],
          close: true,
        );
        _line(canvas, size, stroke, 13, 6, 11.2, 4.2);
        _line(canvas, size, stroke, 15.8, 4.6, 15.5, 2.5);
        _line(canvas, size, stroke, 19.8, 8.6, 21.8, 9);
        _line(canvas, size, stroke, 17.5, 11.4, 19.5, 13);
        break;

      case 'cleaver':
        _poly(
          canvas,
          size,
          stroke,
          [(9.5, 3.5), (19.5, 3.5), (19.5, 12.5), (17.2, 13.8), (16, 12), (14, 14.5), (9.5, 14.5)],
          close: true,
        );
        canvas.drawCircle(_o(size, 16.5, 6.5), _sx(size, 1.2), stroke);
        _poly(canvas, size, stroke, [(9.5, 14.5), (5.2, 18.8), (6.8, 20.4), (11, 16)]);
        _line(canvas, size, stroke, 8.2, 13.2, 12.2, 17.2);
        break;

      case 'totem_staff':
        _line(canvas, size, stroke, 5.5, 21, 13.5, 9.5);
        _poly(
          canvas,
          size,
          stroke,
          [
            (11, 8.5),
            (10.2, 5.2),
            (11.8, 3.2),
            (13.2, 5.6),
            (15.8, 5.6),
            (17.4, 3.2),
            (18.8, 5.2),
            (17.8, 8.6),
            (16.5, 11.2),
            (12.5, 11.2),
          ],
          close: true,
        );
        canvas.drawCircle(_o(size, 13.3, 7.8), _sx(size, 0.8), dotFill);
        canvas.drawCircle(_o(size, 15.9, 7.8), _sx(size, 0.8), dotFill);
        _poly(canvas, size, stroke, [(9.2, 13.2), (11.8, 15), (11.8, 18)]);
        break;

      case 'goblin_bomb':
        canvas.drawCircle(_o(size, 10.8, 14.2), _sx(size, 6.5), stroke);
        _poly(canvas, size, stroke, [(13.8, 8.3), (15.6, 6.5), (17.6, 8.5), (15.8, 10.3)]);
        _poly(canvas, size, stroke, [(16.6, 7.5), (18, 4.8), (19.8, 3.2)]);
        _poly(canvas, size, stroke, [(21, 5.5), (21.5, 6.6), (21.2, 7.8)]);
        _poly(canvas, size, stroke, [(7.5, 13), (8.6, 10.9), (10.8, 10)]);
        break;

      case 'shortbow':
        final bow = Path()
          ..moveTo(_sx(size, 6.2), _sx(size, 3.5))
          ..cubicTo(
            _sx(size, 13.8),
            _sx(size, 6.5),
            _sx(size, 13.8),
            _sx(size, 17.5),
            _sx(size, 6.2),
            _sx(size, 20.5),
          );
        canvas.drawPath(bow, stroke);
        _line(canvas, size, stroke, 6.2, 3.5, 6.2, 20.5);
        _line(canvas, size, stroke, 3.5, 12, 20.5, 12);
        _poly(canvas, size, stroke, [(17.2, 9.5), (20.5, 12), (17.2, 14.5)]);
        _poly(canvas, size, stroke, [(3.5, 10.2), (5.2, 12), (3.5, 13.8)]);
        break;

      case 'crossbow':
        _poly(canvas, size, stroke, [(5, 9.5), (8.5, 6.5), (12, 5.5), (15.5, 6.5), (19, 9.5)]);
        _poly(canvas, size, stroke, [(5, 9.5), (12, 13.2), (19, 9.5)]);
        _line(canvas, size, stroke, 12, 3.5, 12, 20.5);
        _poly(canvas, size, stroke, [(10.2, 5.5), (12, 3.2), (13.8, 5.5)]);
        _line(canvas, size, stroke, 9.8, 17.5, 14.2, 17.5);
        break;

      case 'war_horn':
        final horn = Path()
          ..moveTo(_sx(size, 3.5), _sx(size, 18.2))
          ..cubicTo(
            _sx(size, 9.5),
            _sx(size, 17.8),
            _sx(size, 14.2),
            _sx(size, 13.8),
            _sx(size, 17.2),
            _sx(size, 4.5),
          )
          ..lineTo(_sx(size, 20.2), _sx(size, 11.2))
          ..cubicTo(
            _sx(size, 16.2),
            _sx(size, 16.6),
            _sx(size, 10.5),
            _sx(size, 19.6),
            _sx(size, 4.2),
            _sx(size, 20.2),
          )
          ..close();
        canvas.drawPath(horn, stroke);
        _line(canvas, size, stroke, 11, 14.8, 12.6, 17.4);
        _poly(canvas, size, stroke, [(19.8, 5.2), (21.2, 7), (21.4, 9)]);
        _poly(canvas, size, stroke, [(21, 3), (22.6, 5.2), (22.8, 8)]);
        break;

      case 'buckler':
        canvas.drawCircle(_o(size, 12, 12), _sx(size, 8.5), stroke);
        canvas.drawCircle(_o(size, 12, 12), _sx(size, 2.6), stroke);
        for (final pt in [(12.0, 6.2), (17.8, 12.0), (12.0, 17.8), (6.2, 12.0)]) {
          canvas.drawCircle(_o(size, pt.$1, pt.$2), _sx(size, 0.7), dotFill);
        }
        _line(canvas, size, stroke, 16.2, 5.8, 14.2, 7.8);
        break;

      case 'spear':
        _line(canvas, size, stroke, 3.8, 20.2, 18.2, 5.8);
        _poly(
          canvas,
          size,
          stroke,
          [(15.8, 5), (20.5, 3.5), (19, 8.2), (16.2, 6.8)],
          close: true,
        );
        _poly(canvas, size, stroke, [(14.2, 9.8), (11.2, 9.6), (10.3, 7.4), (11.5, 5.5)]);
        _line(canvas, size, stroke, 12.2, 11.8, 14.4, 14);
        break;

      case 'iron_crown':
        _poly(
          canvas,
          size,
          stroke,
          [(3.5, 18.5), (20.5, 18.5), (20.5, 15.5), (3.5, 15.5)],
          close: true,
        );
        _poly(canvas, size, stroke, [
          (4, 15.5),
          (5.8, 6.5),
          (9.8, 11.2),
          (12, 5),
          (14.2, 11.2),
          (18.2, 6.5),
          (20, 15.5),
        ]);
        _poly(
          canvas,
          size,
          stroke,
          [(12, 10.5), (13.4, 12.5), (12, 14.5), (10.6, 12.5)],
          close: true,
        );
        break;

      case 'potion_flask':
        _line(canvas, size, stroke, 9.5, 3.5, 14.5, 3.5);
        final fl = Path()
          ..moveTo(_sx(size, 10.2), _sx(size, 3.5))
          ..lineTo(_sx(size, 10.2), _sx(size, 8.2))
          ..lineTo(_sx(size, 6.4), _sx(size, 13.5))
          ..cubicTo(
            _sx(size, 5.2),
            _sx(size, 15.2),
            _sx(size, 6),
            _sx(size, 19.5),
            _sx(size, 9.2),
            _sx(size, 20.5),
          )
          ..lineTo(_sx(size, 14.8), _sx(size, 20.5))
          ..cubicTo(
            _sx(size, 18),
            _sx(size, 19.5),
            _sx(size, 18.8),
            _sx(size, 15.2),
            _sx(size, 17.6),
            _sx(size, 13.5),
          )
          ..lineTo(_sx(size, 13.8), _sx(size, 8.2))
          ..lineTo(_sx(size, 13.8), _sx(size, 3.5));
        canvas.drawPath(fl, stroke);
        _poly(canvas, size, stroke, [(7.2, 14.5), (9.8, 13.8), (12.4, 15), (16.8, 14.5)]);
        canvas.drawCircle(_o(size, 10.2, 17.2), _sx(size, 0.8), dotFill);
        break;

      case 'treasure_chest':
        final ch = Path()
          ..moveTo(_sx(size, 3.5), _sx(size, 10.5))
          ..cubicTo(
            _sx(size, 3.5),
            _sx(size, 6.8),
            _sx(size, 6.5),
            _sx(size, 5),
            _sx(size, 12),
            _sx(size, 5),
          )
          ..cubicTo(
            _sx(size, 17.5),
            _sx(size, 5),
            _sx(size, 20.5),
            _sx(size, 6.8),
            _sx(size, 20.5),
            _sx(size, 10.5),
          )
          ..lineTo(_sx(size, 20.5), _sx(size, 18.8))
          ..lineTo(_sx(size, 3.5), _sx(size, 18.8))
          ..close();
        canvas.drawPath(ch, stroke);
        _line(canvas, size, stroke, 3.5, 11.2, 20.5, 11.2);
        _line(canvas, size, stroke, 7.5, 5.6, 7.5, 18.8);
        _line(canvas, size, stroke, 16.5, 5.6, 16.5, 18.8);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(_sx(size, 10.6), _sx(size, 10), _sx(size, 2.8), _sx(size, 3.2)),
            Radius.circular(_sx(size, 0.6)),
          ),
          stroke,
        );
        break;

      case 'loot_pouch':
        _poly(canvas, size, stroke, [
          (8.5, 7.5),
          (6.8, 4),
          (10.2, 5.2),
          (12, 3.5),
          (13.8, 5.2),
          (17.2, 4),
          (15.5, 7.5),
        ]);
        _line(canvas, size, stroke, 8, 8.8, 16, 8.8);
        final lp = Path()
          ..moveTo(_sx(size, 8.5), _sx(size, 8.8))
          ..cubicTo(
            _sx(size, 5.8),
            _sx(size, 11.2),
            _sx(size, 5),
            _sx(size, 15.5),
            _sx(size, 7),
            _sx(size, 18.5),
          )
          ..cubicTo(
            _sx(size, 8.5),
            _sx(size, 20),
            _sx(size, 15.5),
            _sx(size, 20),
            _sx(size, 17),
            _sx(size, 18.5),
          )
          ..cubicTo(
            _sx(size, 19),
            _sx(size, 15.5),
            _sx(size, 18.2),
            _sx(size, 11.2),
            _sx(size, 15.5),
            _sx(size, 8.8),
          );
        canvas.drawPath(lp, stroke);
        canvas.drawCircle(_o(size, 12, 14.5), _sx(size, 2.2), stroke);
        break;

      case 'dungeon_torch':
        final dt = Path()
          ..moveTo(_sx(size, 12), _sx(size, 2.8))
          ..cubicTo(
            _sx(size, 15),
            _sx(size, 5.6),
            _sx(size, 15.8),
            _sx(size, 8.8),
            _sx(size, 12),
            _sx(size, 10.5),
          )
          ..cubicTo(
            _sx(size, 8.2),
            _sx(size, 8.8),
            _sx(size, 9),
            _sx(size, 5.6),
            _sx(size, 12),
            _sx(size, 2.8),
          )
          ..close();
        canvas.drawPath(dt, stroke);
        _poly(
          canvas,
          size,
          stroke,
          [(9.5, 11.8), (14.5, 11.8), (13.4, 20.8), (10.6, 20.8)],
          close: true,
        );
        _line(canvas, size, stroke, 10.2, 15.2, 13.8, 15.2);
        break;

      case 'skeleton_key':
        _poly(
          canvas,
          size,
          stroke,
          [(3.2, 12), (6.8, 8.4), (10.4, 12), (6.8, 15.6)],
          close: true,
        );
        _line(canvas, size, stroke, 10.4, 12, 20.8, 12);
        _line(canvas, size, stroke, 16.2, 12, 16.2, 16.2);
        _line(canvas, size, stroke, 19.2, 12, 19.2, 15.2);
        canvas.drawCircle(_o(size, 6.8, 12), _sx(size, 0.8), dotFill);
        break;

      case 'goblin_banner':
        _line(canvas, size, stroke, 6, 3, 6, 21);
        _poly(
          canvas,
          size,
          stroke,
          [(6, 4.5), (19, 4.5), (16, 8.5), (19, 12.5), (6, 12.5)],
          close: true,
        );
        _line(canvas, size, stroke, 10.5, 7, 10.5, 10);
        break;

      case 'campfire':
        final cf = Path()
          ..moveTo(_sx(size, 12), _sx(size, 3.2))
          ..cubicTo(
            _sx(size, 14.8),
            _sx(size, 6.5),
            _sx(size, 16.5),
            _sx(size, 9.2),
            _sx(size, 15.2),
            _sx(size, 12.2),
          )
          ..cubicTo(
            _sx(size, 14.4),
            _sx(size, 13.8),
            _sx(size, 13.2),
            _sx(size, 14.5),
            _sx(size, 12),
            _sx(size, 14.5),
          )
          ..cubicTo(
            _sx(size, 9.5),
            _sx(size, 14.5),
            _sx(size, 8),
            _sx(size, 12.2),
            _sx(size, 8.8),
            _sx(size, 9.2),
          )
          ..cubicTo(
            _sx(size, 9.5),
            _sx(size, 6.8),
            _sx(size, 10.8),
            _sx(size, 4.8),
            _sx(size, 12),
            _sx(size, 3.2),
          )
          ..close();
        canvas.drawPath(cf, stroke);
        _line(canvas, size, stroke, 4.5, 20, 19.5, 16.5);
        _line(canvas, size, stroke, 4.5, 16.5, 19.5, 20);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _GoblinTabVectorPainter oldDelegate) =>
      oldDelegate.iconKey != iconKey || oldDelegate.color != color;
}
