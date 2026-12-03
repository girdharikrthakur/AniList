import 'dart:math' as math;
import 'package:flutter/material.dart';

enum AdminIconKind {
  dashboard,
  analytics,
  catalog,
  sliders,
  spotlights,
  posts,
  contentStudio,
  users,
  target,
  flag,
  sync,
  server,
  activity,
  shield,
  audit,
  settings,
  command,
  sun,
  moon,
  palette,
  chevronLeft,
  chevronRight,
  menu,
  close,
  refresh,
  wrench,
  download,
  plus,
  search,
  searchOff,
  checkCircle,
  alertTriangle,
  xCircle,
  arrowRight,
  film,
  imageOff,
  zap,
  lock,
  database,
  trophy,
  logOut,
  key,
  trash,
  edit,
  play,
  globe,
  clock,
}

class AdminIcon extends StatelessWidget {
  final AdminIconKind kind;
  final double size;
  final Color? color;
  final double strokeWidth;

  const AdminIcon(
    this.kind, {
    super.key,
    this.size = 18,
    this.color,
    this.strokeWidth = 1.6,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedColor = color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AdminIconPainter(
          kind: kind,
          color: resolvedColor,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _AdminIconPainter extends CustomPainter {
  final AdminIconKind kind;
  final Color color;
  final double strokeWidth;

  const _AdminIconPainter({
    required this.kind,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * s.clamp(0.75, 1.35)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    RRect rr(double x, double y, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x * s, y * s, w * s, h * s), Radius.circular(r * s));

    Offset pt(double x, double y) => Offset(x * s, y * s);

    switch (kind) {
      case AdminIconKind.dashboard:
        canvas.drawRRect(rr(3, 3, 7, 9, 1.5), p);
        canvas.drawRRect(rr(14, 3, 7, 5, 1.5), p);
        canvas.drawRRect(rr(14, 12, 7, 9, 1.5), p);
        canvas.drawRRect(rr(3, 16, 7, 5, 1.5), p);
      case AdminIconKind.analytics:
        canvas.drawLine(pt(18, 20), pt(18, 10), p);
        canvas.drawLine(pt(12, 20), pt(12, 4), p);
        canvas.drawLine(pt(6, 20), pt(6, 14), p);
        canvas.drawLine(pt(3, 20), pt(21, 20), p);
        canvas.drawCircle(pt(12, 4), 1.4 * s, fill);
      case AdminIconKind.catalog:
        canvas.drawRRect(rr(3, 4, 18, 16, 2), p);
        canvas.drawLine(pt(3, 8), pt(21, 8), p);
        canvas.drawLine(pt(7, 4), pt(7, 8), p);
        canvas.drawLine(pt(17, 4), pt(17, 8), p);
        canvas.drawLine(pt(8, 12), pt(16, 12), p);
        canvas.drawLine(pt(8, 16), pt(13, 16), p);
      case AdminIconKind.sliders:
        canvas.drawLine(pt(4, 6), pt(20, 6), p);
        canvas.drawLine(pt(4, 12), pt(20, 12), p);
        canvas.drawLine(pt(4, 18), pt(20, 18), p);
        canvas.drawCircle(pt(9, 6), 2 * s, p);
        canvas.drawCircle(pt(15, 12), 2 * s, p);
        canvas.drawCircle(pt(8, 18), 2 * s, p);
      case AdminIconKind.spotlights:
        // Geometric focal diamond and lens (non-star)
        final path = Path()
          ..moveTo(12 * s, 2 * s)
          ..lineTo(20 * s, 10 * s)
          ..lineTo(12 * s, 18 * s)
          ..lineTo(4 * s, 10 * s)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawCircle(pt(12, 10), 2.3 * s, p);
        canvas.drawLine(pt(12, 18), pt(12, 22), p);
      case AdminIconKind.posts:
        canvas.drawRRect(rr(4, 3, 16, 18, 2), p);
        canvas.drawLine(pt(8, 7), pt(16, 7), p);
        canvas.drawLine(pt(8, 11), pt(16, 11), p);
        canvas.drawLine(pt(8, 15), pt(12, 15), p);
      case AdminIconKind.contentStudio:
        canvas.drawRRect(rr(3, 3, 18, 18, 3), p);
        canvas.drawLine(pt(7, 9), pt(17, 9), p);
        canvas.drawLine(pt(7, 13), pt(14, 13), p);
        canvas.drawLine(pt(7, 17), pt(11, 17), p);
        canvas.drawCircle(pt(17, 16), 1.6 * s, p);
      case AdminIconKind.users:
        canvas.drawCircle(pt(9, 7.5), 3.2 * s, p);
        final path = Path()
          ..moveTo(3 * s, 20 * s)
          ..quadraticBezierTo(3 * s, 14.5 * s, 9 * s, 14.5 * s)
          ..quadraticBezierTo(15 * s, 14.5 * s, 15 * s, 20 * s);
        canvas.drawPath(path, p);
        canvas.drawCircle(pt(16.5, 8.5), 2.3 * s, p);
        final path2 = Path()
          ..moveTo(16.5 * s, 14.8 * s)
          ..quadraticBezierTo(21 * s, 15.2 * s, 21 * s, 20 * s);
        canvas.drawPath(path2, p);
      case AdminIconKind.target:
        canvas.drawCircle(pt(12, 12), 9 * s, p);
        canvas.drawCircle(pt(12, 12), 5 * s, p);
        canvas.drawCircle(pt(12, 12), 1.5 * s, fill);
      case AdminIconKind.flag:
        canvas.drawLine(pt(5, 3), pt(5, 21), p);
        final path = Path()
          ..moveTo(5 * s, 4 * s)
          ..lineTo(19 * s, 4 * s)
          ..lineTo(16.5 * s, 8.5 * s)
          ..lineTo(19 * s, 13 * s)
          ..lineTo(5 * s, 13 * s);
        canvas.drawPath(path, p);
      case AdminIconKind.sync:
        final rect = Rect.fromCircle(center: pt(12, 12), radius: 7.5 * s);
        canvas.drawArc(rect, -0.35, math.pi * 0.85, false, p);
        canvas.drawArc(rect, math.pi - 0.35, math.pi * 0.85, false, p);
        canvas.drawLine(pt(18.5, 6), pt(19.5, 9.5), p);
        canvas.drawLine(pt(19.5, 9.5), pt(16, 9.5), p);
        canvas.drawLine(pt(5.5, 18), pt(4.5, 14.5), p);
        canvas.drawLine(pt(4.5, 14.5), pt(8, 14.5), p);
      case AdminIconKind.server:
        canvas.drawRRect(rr(3, 4, 18, 7, 2), p);
        canvas.drawRRect(rr(3, 13, 18, 7, 2), p);
        canvas.drawCircle(pt(7, 7.5), 1 * s, fill);
        canvas.drawCircle(pt(7, 16.5), 1 * s, fill);
        canvas.drawLine(pt(11, 7.5), pt(17, 7.5), p);
        canvas.drawLine(pt(11, 16.5), pt(17, 16.5), p);
      case AdminIconKind.activity:
        final path = Path()
          ..moveTo(3 * s, 12 * s)
          ..lineTo(7 * s, 12 * s)
          ..lineTo(10 * s, 5 * s)
          ..lineTo(14 * s, 19 * s)
          ..lineTo(17 * s, 12 * s)
          ..lineTo(21 * s, 12 * s);
        canvas.drawPath(path, p);
      case AdminIconKind.shield:
        final path = Path()
          ..moveTo(12 * s, 3 * s)
          ..lineTo(19.5 * s, 6 * s)
          ..lineTo(19.5 * s, 12 * s)
          ..quadraticBezierTo(19.5 * s, 18 * s, 12 * s, 21 * s)
          ..quadraticBezierTo(4.5 * s, 18 * s, 4.5 * s, 12 * s)
          ..lineTo(4.5 * s, 6 * s)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(9.5, 12), pt(11.3, 13.8), p);
        canvas.drawLine(pt(11.3, 13.8), pt(15, 10), p);
      case AdminIconKind.audit:
        canvas.drawRRect(rr(4, 3, 16, 18, 2), p);
        canvas.drawLine(pt(8, 8), pt(16, 8), p);
        canvas.drawLine(pt(8, 12), pt(16, 12), p);
        canvas.drawLine(pt(8, 16), pt(12, 16), p);
      case AdminIconKind.settings:
        canvas.drawCircle(pt(12, 12), 3 * s, p);
        canvas.drawCircle(pt(12, 12), 7.5 * s, p);
        for (int i = 0; i < 4; i++) {
          final a = i * math.pi / 2;
          canvas.drawLine(
            Offset((12 + math.cos(a) * 7.5) * s, (12 + math.sin(a) * 7.5) * s),
            Offset((12 + math.cos(a) * 10) * s, (12 + math.sin(a) * 10) * s),
            p,
          );
        }
      case AdminIconKind.command:
        canvas.drawRRect(rr(9, 9, 6, 6, 0.5), p);
        canvas.drawRRect(rr(4, 4, 5, 5, 2.5), p);
        canvas.drawRRect(rr(15, 4, 5, 5, 2.5), p);
        canvas.drawRRect(rr(4, 15, 5, 5, 2.5), p);
        canvas.drawRRect(rr(15, 15, 5, 5, 2.5), p);
      case AdminIconKind.sun:
        canvas.drawCircle(pt(12, 12), 4 * s, p);
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          canvas.drawLine(
            Offset((12 + math.cos(a) * 6.8) * s, (12 + math.sin(a) * 6.8) * s),
            Offset((12 + math.cos(a) * 9.5) * s, (12 + math.sin(a) * 9.5) * s),
            p,
          );
        }
      case AdminIconKind.moon:
        final path = Path()
          ..moveTo(19 * s, 14.5 * s)
          ..arcToPoint(pt(9.5, 5), radius: Radius.circular(7 * s), clockwise: false)
          ..arcToPoint(pt(19, 14.5), radius: Radius.circular(8.5 * s), largeArc: true, clockwise: false);
        canvas.drawPath(path, p);
      case AdminIconKind.palette:
        canvas.drawCircle(pt(12, 12), 8.5 * s, p);
        canvas.drawCircle(pt(9, 9.5), 1.2 * s, fill);
        canvas.drawCircle(pt(14.5, 9), 1.2 * s, fill);
        canvas.drawCircle(pt(15.5, 14), 1.2 * s, fill);
        canvas.drawCircle(pt(9.5, 15), 1.2 * s, fill);
      case AdminIconKind.chevronLeft:
        final path = Path()
          ..moveTo(15 * s, 6 * s)
          ..lineTo(9 * s, 12 * s)
          ..lineTo(15 * s, 18 * s);
        canvas.drawPath(path, p);
      case AdminIconKind.chevronRight:
        final path = Path()
          ..moveTo(9 * s, 6 * s)
          ..lineTo(15 * s, 12 * s)
          ..lineTo(9 * s, 18 * s);
        canvas.drawPath(path, p);
      case AdminIconKind.menu:
        canvas.drawLine(pt(4, 7), pt(20, 7), p);
        canvas.drawLine(pt(4, 12), pt(20, 12), p);
        canvas.drawLine(pt(4, 17), pt(20, 17), p);
      case AdminIconKind.close:
        canvas.drawLine(pt(6, 6), pt(18, 18), p);
        canvas.drawLine(pt(18, 6), pt(6, 18), p);
      case AdminIconKind.refresh:
        final rect = Rect.fromCircle(center: pt(12, 12), radius: 7.5 * s);
        canvas.drawArc(rect, -0.4, math.pi * 1.65, false, p);
        canvas.drawLine(pt(19, 5), pt(19.5, 9), p);
        canvas.drawLine(pt(19.5, 9), pt(15.5, 9), p);
      case AdminIconKind.wrench:
        canvas.drawLine(pt(14.5, 6.5), pt(5.5, 15.5), p);
        canvas.drawCircle(pt(16.5, 7.5), 3.2 * s, p);
        canvas.drawLine(pt(5.5, 15.5), pt(8.5, 18.5), p);
        canvas.drawLine(pt(8.5, 18.5), pt(15, 12), p);
      case AdminIconKind.download:
        canvas.drawLine(pt(12, 4), pt(12, 15), p);
        canvas.drawLine(pt(8, 11.5), pt(12, 15.5), p);
        canvas.drawLine(pt(16, 11.5), pt(12, 15.5), p);
        final path = Path()
          ..moveTo(4 * s, 16 * s)
          ..lineTo(4 * s, 19 * s)
          ..lineTo(20 * s, 19 * s)
          ..lineTo(20 * s, 16 * s);
        canvas.drawPath(path, p);
      case AdminIconKind.plus:
        canvas.drawLine(pt(12, 5), pt(12, 19), p);
        canvas.drawLine(pt(5, 12), pt(19, 12), p);
      case AdminIconKind.search:
        canvas.drawCircle(pt(10.5, 10.5), 6.5 * s, p);
        canvas.drawLine(pt(15.3, 15.3), pt(20, 20), p);
      case AdminIconKind.searchOff:
        canvas.drawCircle(pt(10.5, 10.5), 6.5 * s, p);
        canvas.drawLine(pt(15.3, 15.3), pt(20, 20), p);
        canvas.drawLine(pt(8.5, 8.5), pt(12.5, 12.5), p);
        canvas.drawLine(pt(12.5, 8.5), pt(8.5, 12.5), p);
      case AdminIconKind.checkCircle:
        canvas.drawCircle(pt(12, 12), 9 * s, p);
        canvas.drawLine(pt(8.5, 12.2), pt(10.8, 14.5), p);
        canvas.drawLine(pt(10.8, 14.5), pt(15.5, 9.5), p);
      case AdminIconKind.alertTriangle:
        final path = Path()
          ..moveTo(12 * s, 3.5 * s)
          ..lineTo(21 * s, 19.5 * s)
          ..lineTo(3 * s, 19.5 * s)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(12, 9.5), pt(12, 14), p);
        canvas.drawCircle(pt(12, 16.8), 0.9 * s, fill);
      case AdminIconKind.xCircle:
        canvas.drawCircle(pt(12, 12), 9 * s, p);
        canvas.drawLine(pt(9, 9), pt(15, 15), p);
        canvas.drawLine(pt(15, 9), pt(9, 15), p);
      case AdminIconKind.arrowRight:
        canvas.drawLine(pt(5, 12), pt(19, 12), p);
        canvas.drawLine(pt(13.5, 6.5), pt(19, 12), p);
        canvas.drawLine(pt(13.5, 17.5), pt(19, 12), p);
      case AdminIconKind.film:
        canvas.drawRRect(rr(3, 4, 18, 16, 2), p);
        canvas.drawLine(pt(7, 4), pt(7, 20), p);
        canvas.drawLine(pt(17, 4), pt(17, 20), p);
        canvas.drawLine(pt(3, 12), pt(21, 12), p);
      case AdminIconKind.imageOff:
        canvas.drawRRect(rr(3, 4, 18, 16, 2), p);
        canvas.drawLine(pt(4, 4), pt(20, 20), p);
        canvas.drawCircle(pt(8.5, 9), 1.3 * s, fill);
      case AdminIconKind.zap:
        final path = Path()
          ..moveTo(13 * s, 2.5 * s)
          ..lineTo(5 * s, 13.5 * s)
          ..lineTo(12 * s, 13.5 * s)
          ..lineTo(11 * s, 21.5 * s)
          ..lineTo(19 * s, 10.5 * s)
          ..lineTo(12 * s, 10.5 * s)
          ..close();
        canvas.drawPath(path, p);
      case AdminIconKind.lock:
        canvas.drawRRect(rr(5, 11, 14, 9, 2), p);
        final arc = Path()
          ..moveTo(8 * s, 11 * s)
          ..lineTo(8 * s, 8 * s)
          ..arcToPoint(pt(16, 8), radius: Radius.circular(4 * s))
          ..lineTo(16 * s, 11 * s);
        canvas.drawPath(arc, p);
      case AdminIconKind.database:
        canvas.drawOval(Rect.fromLTWH(5 * s, 4 * s, 14 * s, 4.5 * s), p);
        canvas.drawLine(pt(5, 6.2), pt(5, 18), p);
        canvas.drawLine(pt(19, 6.2), pt(19, 18), p);
        canvas.drawArc(Rect.fromLTWH(5 * s, 10 * s, 14 * s, 4.5 * s), 0, math.pi, false, p);
        canvas.drawArc(Rect.fromLTWH(5 * s, 15.8 * s, 14 * s, 4.5 * s), 0, math.pi, false, p);
      case AdminIconKind.trophy:
        final path = Path()
          ..moveTo(7 * s, 4 * s)
          ..lineTo(17 * s, 4 * s)
          ..lineTo(16 * s, 11 * s)
          ..quadraticBezierTo(16 * s, 14.5 * s, 12 * s, 15 * s)
          ..quadraticBezierTo(8 * s, 14.5 * s, 8 * s, 11 * s)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawLine(pt(12, 15), pt(12, 19.5), p);
        canvas.drawLine(pt(8, 19.5), pt(16, 19.5), p);
      case AdminIconKind.logOut:
        final path = Path()
          ..moveTo(10 * s, 4 * s)
          ..lineTo(5 * s, 4 * s)
          ..lineTo(5 * s, 20 * s)
          ..lineTo(10 * s, 20 * s);
        canvas.drawPath(path, p);
        canvas.drawLine(pt(10, 12), pt(20, 12), p);
        canvas.drawLine(pt(16.5, 8.5), pt(20, 12), p);
        canvas.drawLine(pt(16.5, 15.5), pt(20, 12), p);
      case AdminIconKind.key:
        canvas.drawCircle(pt(8, 15), 4 * s, p);
        canvas.drawLine(pt(11, 12), pt(19, 4), p);
        canvas.drawLine(pt(16, 7), pt(19, 10), p);
      case AdminIconKind.trash:
        canvas.drawLine(pt(4, 6), pt(20, 6), p);
        canvas.drawRRect(rr(6, 6, 12, 14, 1.5), p);
        canvas.drawLine(pt(9.5, 3.5), pt(14.5, 3.5), p);
        canvas.drawLine(pt(10, 10), pt(10, 16), p);
        canvas.drawLine(pt(14, 10), pt(14, 16), p);
      case AdminIconKind.edit:
        final path = Path()
          ..moveTo(4 * s, 20 * s)
          ..lineTo(8.5 * s, 19 * s)
          ..lineTo(19 * s, 8.5 * s)
          ..lineTo(15.5 * s, 5 * s)
          ..lineTo(5 * s, 15.5 * s)
          ..close();
        canvas.drawPath(path, p);
      case AdminIconKind.play:
        final path = Path()
          ..moveTo(7 * s, 5 * s)
          ..lineTo(19 * s, 12 * s)
          ..lineTo(7 * s, 19 * s)
          ..close();
        canvas.drawPath(path, p);
      case AdminIconKind.globe:
        canvas.drawCircle(pt(12, 12), 9 * s, p);
        canvas.drawOval(Rect.fromCenter(center: pt(12, 12), width: 8 * s, height: 18 * s), p);
        canvas.drawLine(pt(3, 12), pt(21, 12), p);
      case AdminIconKind.clock:
        canvas.drawCircle(pt(12, 12), 9 * s, p);
        canvas.drawLine(pt(12, 7.5), pt(12, 12), p);
        canvas.drawLine(pt(12, 12), pt(15.5, 14), p);
    }
  }

  @override
  bool shouldRepaint(covariant _AdminIconPainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
