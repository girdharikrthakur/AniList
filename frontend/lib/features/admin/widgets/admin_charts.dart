import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';

class ActivityChartPoint {
  final String label;
  final int ratings;
  final int signups;

  const ActivityChartPoint({
    required this.label,
    required this.ratings,
    required this.signups,
  });
}

class AdminActivityAreaChart extends StatefulWidget {
  final List<ActivityChartPoint> points;
  final double height;

  const AdminActivityAreaChart({
    super.key,
    required this.points,
    this.height = 220,
  });

  @override
  State<AdminActivityAreaChart> createState() => _AdminActivityAreaChartState();
}

class _AdminActivityAreaChartState extends State<AdminActivityAreaChart> {
  int? _hoverIndex;

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    if (widget.points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'No 14-day activity recorded yet',
            style: TextStyle(fontSize: 12, color: p.textMuted),
          ),
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          const leftPad = 34.0;
          const rightPad = 12.0;
          const topPad = 12.0;
          const bottomPad = 24.0;
          final plotW = math.max(1.0, w - leftPad - rightPad);

          void updateIndex(Offset localPos) {
            if (widget.points.length <= 1) {
              setState(() => _hoverIndex = 0);
              return;
            }
            final relX = (localPos.dx - leftPad).clamp(0.0, plotW);
            final idx = ((relX / plotW) * (widget.points.length - 1)).round();
            if (_hoverIndex != idx) {
              setState(() => _hoverIndex = idx);
            }
          }

          final activePoint = _hoverIndex != null && _hoverIndex! < widget.points.length
              ? widget.points[_hoverIndex!]
              : null;

          return Stack(
            children: [
              MouseRegion(
                onHover: (e) => updateIndex(e.localPosition),
                onExit: (_) => setState(() => _hoverIndex = null),
                child: GestureDetector(
                  onTapDown: (d) => updateIndex(d.localPosition),
                  onHorizontalDragUpdate: (d) => updateIndex(d.localPosition),
                  child: CustomPaint(
                    size: Size(w, widget.height),
                    painter: _AreaChartPainter(
                      points: widget.points,
                      hoverIndex: _hoverIndex,
                      gridColor: p.isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFF94A3B8).withValues(alpha: 0.25),
                      axisTextColor: p.textMuted,
                      leftPad: leftPad,
                      rightPad: rightPad,
                      topPad: topPad,
                      bottomPad: bottomPad,
                    ),
                  ),
                ),
              ),
              if (activePoint != null)
                Positioned(
                  top: 6,
                  right: 10,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F141F).withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activePoint.label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFF8FAFC),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: AdminPalette.orange,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Ratings: ${activePoint.ratings}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFFCBD5E1),
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: AdminPalette.sky,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Signups: ${activePoint.signups}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFFCBD5E1),
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _AreaChartPainter extends CustomPainter {
  final List<ActivityChartPoint> points;
  final int? hoverIndex;
  final Color gridColor;
  final Color axisTextColor;
  final double leftPad;
  final double rightPad;
  final double topPad;
  final double bottomPad;

  _AreaChartPainter({
    required this.points,
    required this.hoverIndex,
    required this.gridColor,
    required this.axisTextColor,
    required this.leftPad,
    required this.rightPad,
    required this.topPad,
    required this.bottomPad,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    int maxVal = 1;
    for (final pt in points) {
      maxVal = math.max(maxVal, math.max(pt.ratings, pt.signups));
    }
    // Round up slightly for clean axis ticks
    final step = math.max(1, (maxVal / 4).ceil());
    final axisMax = step * 4;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // Horizontal dashed gridlines & Y labels
    for (int i = 0; i <= 4; i++) {
      final y = topPad + plotH * (1 - i / 4);
      _drawDashedLine(canvas, Offset(leftPad, y), Offset(leftPad + plotW, y), gridPaint);
      final labelVal = step * i;
      final tp = TextPainter(
        text: TextSpan(
          text: '$labelVal',
          style: TextStyle(fontSize: 10, color: axisTextColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    final n = points.length;
    List<Offset> buildCoords(int Function(ActivityChartPoint) getVal) {
      return List.generate(n, (i) {
        final x = n == 1 ? leftPad + plotW / 2 : leftPad + (i / (n - 1)) * plotW;
        final ratio = getVal(points[i]) / axisMax;
        final y = topPad + plotH * (1 - ratio.clamp(0.0, 1.0));
        return Offset(x, y);
      });
    }

    final signupCoords = buildCoords((pt) => pt.signups);
    final ratingCoords = buildCoords((pt) => pt.ratings);

    _drawSmoothArea(
      canvas: canvas,
      coords: signupCoords,
      baselineY: topPad + plotH,
      strokeColor: AdminPalette.sky,
      fillAlphaTop: 0.28,
    );
    _drawSmoothArea(
      canvas: canvas,
      coords: ratingCoords,
      baselineY: topPad + plotH,
      strokeColor: AdminPalette.orange,
      fillAlphaTop: 0.36,
    );

    // X-axis sparse labels
    final labelStep = math.max(1, (n / 6).ceil());
    for (int i = 0; i < n; i += labelStep) {
      final x = n == 1 ? leftPad + plotW / 2 : leftPad + (i / (n - 1)) * plotW;
      final tp = TextPainter(
        text: TextSpan(
          text: points[i].label,
          style: TextStyle(fontSize: 10, color: axisTextColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((x - tp.width / 2).clamp(leftPad, size.width - tp.width - 2), topPad + plotH + 6));
    }

    // Hover crosshair & dots
    if (hoverIndex != null && hoverIndex! >= 0 && hoverIndex! < n) {
      final idx = hoverIndex!;
      final x = ratingCoords[idx].dx;
      canvas.drawLine(
        Offset(x, topPad),
        Offset(x, topPad + plotH),
        Paint()
          ..color = axisTextColor.withValues(alpha: 0.4)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(signupCoords[idx], 4, Paint()..color = AdminPalette.sky);
      canvas.drawCircle(ratingCoords[idx], 4, Paint()..color = AdminPalette.orange);
    }
  }

  void _drawSmoothArea({
    required Canvas canvas,
    required List<Offset> coords,
    required double baselineY,
    required Color strokeColor,
    required double fillAlphaTop,
  }) {
    if (coords.isEmpty) return;
    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (int i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, baselineY)
      ..lineTo(coords.first.dx, baselineY)
      ..close();

    final rect = Rect.fromLTRB(coords.first.dx, 0, coords.last.dx, baselineY);
    final shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        strokeColor.withValues(alpha: fillAlphaTop),
        strokeColor.withValues(alpha: 0.0),
      ],
    ).createShader(rect);

    canvas.drawPath(fillPath, Paint()..shader = shader);
    canvas.drawPath(
      linePath,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawDashedLine(Canvas canvas, Offset start, Offset end, Paint paint) {
    const dash = 4.0;
    const gap = 4.0;
    double x = start.dx;
    while (x < end.dx) {
      final next = math.min(x + dash, end.dx);
      canvas.drawLine(Offset(x, start.dy), Offset(next, end.dy), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _AreaChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.hoverIndex != hoverIndex ||
        oldDelegate.gridColor != gridColor;
  }
}

class FormatBarItem {
  final String name;
  final int count;

  const FormatBarItem({required this.name, required this.count});
}

class AdminFormatBarChart extends StatefulWidget {
  final List<FormatBarItem> items;
  final double height;

  const AdminFormatBarChart({
    super.key,
    required this.items,
    this.height = 220,
  });

  @override
  State<AdminFormatBarChart> createState() => _AdminFormatBarChartState();
}

class _AdminFormatBarChartState extends State<AdminFormatBarChart> {
  int? _hoverIndex;

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    if (widget.items.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text('No format breakdown available', style: TextStyle(fontSize: 12, color: p.textMuted)),
        ),
      );
    }

    final displayItems = widget.items.take(7).toList();
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          const leftPad = 36.0;
          const rightPad = 8.0;
          final plotW = math.max(1.0, w - leftPad - rightPad);

          void updateIndex(Offset pos) {
            final relX = (pos.dx - leftPad).clamp(0.0, plotW);
            final slotW = plotW / displayItems.length;
            final idx = (relX / slotW).floor().clamp(0, displayItems.length - 1);
            if (_hoverIndex != idx) setState(() => _hoverIndex = idx);
          }

          final hovered = _hoverIndex != null ? displayItems[_hoverIndex!] : null;

          return Stack(
            children: [
              MouseRegion(
                onHover: (e) => updateIndex(e.localPosition),
                onExit: (_) => setState(() => _hoverIndex = null),
                child: GestureDetector(
                  onTapDown: (d) => updateIndex(d.localPosition),
                  child: CustomPaint(
                    size: Size(w, widget.height),
                    painter: _BarChartPainter(
                      items: displayItems,
                      hoverIndex: _hoverIndex,
                      gridColor: p.isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : const Color(0xFF94A3B8).withValues(alpha: 0.25),
                      axisTextColor: p.textMuted,
                    ),
                  ),
                ),
              ),
              if (hovered != null)
                Positioned(
                  top: 6,
                  right: 8,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F141F).withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                      ),
                      child: Text(
                        '${hovered.name}: ${hovered.count} titles',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFF8FAFC),
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _BarChartPainter extends CustomPainter {
  final List<FormatBarItem> items;
  final int? hoverIndex;
  final Color gridColor;
  final Color axisTextColor;

  _BarChartPainter({
    required this.items,
    required this.hoverIndex,
    required this.gridColor,
    required this.axisTextColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 36.0;
    const rightPad = 8.0;
    const topPad = 12.0;
    const bottomPad = 24.0;
    final plotW = math.max(1.0, size.width - leftPad - rightPad);
    final plotH = math.max(1.0, size.height - topPad - bottomPad);

    int maxVal = 1;
    for (final it in items) {
      maxVal = math.max(maxVal, it.count);
    }
    final step = math.max(1, (maxVal / 4).ceil());
    final axisMax = step * 4;

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = topPad + plotH * (1 - i / 4);
      canvas.drawLine(Offset(leftPad, y), Offset(leftPad + plotW, y), gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: '${step * i}',
          style: TextStyle(fontSize: 10, color: axisTextColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    final slotW = plotW / items.length;
    final barW = math.min(36.0, slotW * 0.56);

    for (int i = 0; i < items.length; i++) {
      final it = items[i];
      final ratio = (it.count / axisMax).clamp(0.0, 1.0);
      final barH = math.max(2.0, ratio * plotH);
      final x = leftPad + i * slotW + (slotW - barW) / 2;
      final y = topPad + plotH - barH;
      final isHovered = hoverIndex == i;

      final rect = RRect.fromRectAndCorners(
        Rect.fromLTWH(x, y, barW, barH),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = isHovered ? AdminPalette.orangeBright : AdminPalette.orange,
      );

      final shortLabel = it.name.length > 7 ? '${it.name.substring(0, 6)}.' : it.name;
      final tp = TextPainter(
        text: TextSpan(
          text: shortLabel,
          style: TextStyle(fontSize: 10, color: axisTextColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + (barW - tp.width) / 2, topPad + plotH + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.hoverIndex != hoverIndex ||
        oldDelegate.gridColor != gridColor;
  }
}
