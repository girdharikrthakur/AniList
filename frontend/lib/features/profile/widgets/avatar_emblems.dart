import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

enum EmblemShape {
  strawHat,
  leafSwirl,
  scoutWings,
  katanaHilt,
  alchemySeal,
  toriiGate,
  kitsuneMask,
  capsuleOrb,
  soulMask,
  mechaVisor,
}

class AvatarEmblemPreset {
  final String id;
  final String label;
  final Color startColor;
  final Color endColor;
  final Color primaryColor;
  final Color secondaryColor;
  final EmblemShape shape;

  const AvatarEmblemPreset({
    required this.id,
    required this.label,
    required this.startColor,
    required this.endColor,
    required this.primaryColor,
    required this.secondaryColor,
    required this.shape,
  });
}

const List<AvatarEmblemPreset> kAvatarEmblemPresets = [
  AvatarEmblemPreset(
    id: 'strawhat',
    label: 'Straw Hat',
    startColor: Color(0xFFD97706),
    endColor: Color(0xFF991B1B),
    primaryColor: Color(0xFFFEF3C7),
    secondaryColor: Color(0xFFEF4444),
    shape: EmblemShape.strawHat,
  ),
  AvatarEmblemPreset(
    id: 'leaf',
    label: 'Leaf Crest',
    startColor: Color(0xFF065F46),
    endColor: Color(0xFF0F766E),
    primaryColor: Color(0xFFECFDF5),
    secondaryColor: Color(0xFF6EE7B7),
    shape: EmblemShape.leafSwirl,
  ),
  AvatarEmblemPreset(
    id: 'wings',
    label: 'Scout Wings',
    startColor: Color(0xFF1E3A8A),
    endColor: Color(0xFF4338CA),
    primaryColor: Color(0xFFF8FAFC),
    secondaryColor: Color(0xFF7DD3FC),
    shape: EmblemShape.scoutWings,
  ),
  AvatarEmblemPreset(
    id: 'katana',
    label: 'Katana Hilt',
    startColor: Color(0xFF0F172A),
    endColor: Color(0xFF991B1B),
    primaryColor: Color(0xFFF1F5F9),
    secondaryColor: Color(0xFFFBBF24),
    shape: EmblemShape.katanaHilt,
  ),
  AvatarEmblemPreset(
    id: 'alchemy',
    label: 'Alchemy Seal',
    startColor: Color(0xFF581C87),
    endColor: Color(0xFFB45309),
    primaryColor: Color(0xFFF3E8FF),
    secondaryColor: Color(0xFFFCD34D),
    shape: EmblemShape.alchemySeal,
  ),
  AvatarEmblemPreset(
    id: 'torii',
    label: 'Shrine Gate',
    startColor: Color(0xFF991B1B),
    endColor: Color(0xFFEA580C),
    primaryColor: Color(0xFFFFF7ED),
    secondaryColor: Color(0xFFFDE047),
    shape: EmblemShape.toriiGate,
  ),
  AvatarEmblemPreset(
    id: 'kitsune',
    label: 'Mask Seal',
    startColor: Color(0xFF831843),
    endColor: Color(0xFF6D28D9),
    primaryColor: Color(0xFFFFF1F2),
    secondaryColor: Color(0xFFFB7185),
    shape: EmblemShape.kitsuneMask,
  ),
  AvatarEmblemPreset(
    id: 'capsule',
    label: 'Capsule Orb',
    startColor: Color(0xFFB91C1C),
    endColor: Color(0xFF1E293B),
    primaryColor: Color(0xFFFFFFFF),
    secondaryColor: Color(0xFFFCA5A5),
    shape: EmblemShape.capsuleOrb,
  ),
  AvatarEmblemPreset(
    id: 'hollow',
    label: 'Hollow Mask',
    startColor: Color(0xFF090D16),
    endColor: Color(0xFF7F1D1D),
    primaryColor: Color(0xFFF8FAFC),
    secondaryColor: Color(0xFFF87171),
    shape: EmblemShape.soulMask,
  ),
  AvatarEmblemPreset(
    id: 'mecha',
    label: 'Mecha V-Fin',
    startColor: Color(0xFF0C4A6E),
    endColor: Color(0xFF3730A3),
    primaryColor: Color(0xFFF8FAFC),
    secondaryColor: Color(0xFF38BDF8),
    shape: EmblemShape.mechaVisor,
  ),
];

/// Resolves preset metadata from an uploaded golden or standard emblem filename.
AvatarEmblemPreset? resolveGoldenEmblemFromUrl(String? avatarUrl) {
  final raw = avatarUrl?.trim() ?? '';
  if (raw.isEmpty) return null;
  final match = RegExp(r'emblem_gold_([a-z0-9_]+)', caseSensitive: false)
      .firstMatch(raw);
  if (match == null) return null;
  final id = match.group(1)?.toLowerCase();
  if (id == null) return null;
  for (final preset in kAvatarEmblemPresets) {
    if (preset.id == id) return preset;
  }
  return null;
}

/// Draws crisp two-tone minimalist anime-inspired vector emblems
/// (and animated metallic golden variants for AniTrack Supporters).
class EmblemPresetPainter extends CustomPainter {
  final AvatarEmblemPreset preset;
  final bool isGolden;
  final double animationProgress;

  const EmblemPresetPainter({
    required this.preset,
    this.isGolden = false,
    this.animationProgress = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = size.center(Offset.zero);
    if (isGolden) {
      final bgPaint = Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, size.height),
          const [
            Color(0xFF231907),
            Color(0xFF47310B),
            Color(0xFF1A1205),
          ],
          const [0.0, 0.52, 1.0],
        );
      canvas.drawRect(rect, bgPaint);

      // Soft radial bronze/gold inner glow
      final radialGlow = Paint()
        ..shader = ui.Gradient.radial(
          center,
          size.width * 0.48,
          [
            const Color(0xFFFDE047).withValues(alpha: 0.24),
            const Color(0xFFB45309).withValues(alpha: 0.04),
            Colors.transparent,
          ],
          const [0.0, 0.55, 1.0],
        );
      canvas.drawRect(rect, radialGlow);

      // Animated double golden framing ring
      final pulse = 0.72 + 0.28 * math.sin(animationProgress * math.pi * 2);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.04
        ..shader = ui.Gradient.linear(
          Offset(0, size.height * 0.1),
          Offset(size.width, size.height * 0.9),
          [
            const Color(0xFFFFF3B0).withValues(alpha: pulse),
            const Color(0xFFF59E0B),
            const Color(0xFFFDE047).withValues(alpha: pulse),
          ],
          const [0.0, 0.5, 1.0],
        );
      canvas.drawCircle(center, size.width * 0.43, ringPaint);
    } else {
      // Standard emblems: crisp flat single-color minimalist badge
      final flatBgPaint = Paint()..color = preset.startColor;
      canvas.drawRect(rect, flatBgPaint);
    }

    final primaryTone = isGolden ? const Color(0xFFFFF3B0) : Colors.white;
    final secondaryTone = isGolden ? const Color(0xFFF59E0B) : Colors.white;

    final fgStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = size.width * 0.052
      ..color = primaryTone;

    final accentStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = size.width * 0.052
      ..color = secondaryTone;

    final accentFill = Paint()
      ..style = PaintingStyle.fill
      ..color = secondaryTone;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final u = size.width / 100;

    switch (preset.shape) {
      case EmblemShape.strawHat:
        final crown = Path()
          ..moveTo(31 * u, 54 * u)
          ..quadraticBezierTo(34 * u, 28 * u, cx, 28 * u)
          ..quadraticBezierTo(66 * u, 28 * u, 69 * u, 54 * u)
          ..close();
        canvas.drawPath(crown, fgStroke..strokeWidth = 5.0 * u);
        canvas.drawLine(
          Offset(18 * u, 57 * u),
          Offset(82 * u, 57 * u),
          fgStroke..strokeWidth = 6.0 * u,
        );
        // Two-tone contrasting ribbon band
        canvas.drawLine(
          Offset(31 * u, 47 * u),
          Offset(69 * u, 47 * u),
          accentStroke..strokeWidth = 6.2 * u,
        );
        break;

      case EmblemShape.leafSwirl:
        final coil = Path()
          ..moveTo(cx, cy)
          ..arcTo(
            Rect.fromCircle(center: Offset(cx, cy), radius: 8 * u),
            0,
            math.pi * 1.4,
            false,
          )
          ..arcTo(
            Rect.fromCircle(center: Offset(cx, cy), radius: 17 * u),
            math.pi * 1.4,
            math.pi * 1.65,
            false,
          );
        canvas.drawPath(coil, fgStroke..strokeWidth = 5.0 * u);
        final leaf = Path()
          ..moveTo(67 * u, 50 * u)
          ..lineTo(79 * u, 42 * u)
          ..lineTo(72 * u, 57 * u);
        canvas.drawPath(leaf, accentStroke..strokeWidth = 4.8 * u);
        canvas.drawLine(
          Offset(31 * u, 66 * u),
          Offset(22 * u, 74 * u),
          accentStroke..strokeWidth = 4.8 * u,
        );
        break;

      case EmblemShape.scoutWings:
        final leftWing = Path()
          ..moveTo(47 * u, 68 * u)
          ..lineTo(25 * u, 40 * u)
          ..lineTo(31 * u, 26 * u)
          ..lineTo(47 * u, 44 * u)
          ..close();
        final rightWing = Path()
          ..moveTo(53 * u, 68 * u)
          ..lineTo(75 * u, 40 * u)
          ..lineTo(69 * u, 26 * u)
          ..lineTo(53 * u, 44 * u)
          ..close();
        canvas.drawPath(leftWing, fgStroke..strokeWidth = 4.6 * u);
        canvas.drawPath(rightWing, accentStroke..strokeWidth = 4.6 * u);
        canvas.drawLine(
          Offset(cx, 30 * u),
          Offset(cx, 74 * u),
          fgStroke..strokeWidth = 4.2 * u,
        );
        break;

      case EmblemShape.katanaHilt:
        // Bright steel blade + warm contrasting guard & hilt wrap
        canvas.drawLine(
          Offset(74 * u, 24 * u),
          Offset(42 * u, 56 * u),
          fgStroke..strokeWidth = 5.5 * u,
        );
        canvas.drawLine(
          Offset(36 * u, 48 * u),
          Offset(50 * u, 62 * u),
          accentStroke..strokeWidth = 6.2 * u,
        );
        canvas.drawLine(
          Offset(40 * u, 58 * u),
          Offset(26 * u, 72 * u),
          accentStroke..strokeWidth = 6.2 * u,
        );
        break;

      case EmblemShape.alchemySeal:
        canvas.drawCircle(
          Offset(cx, cy),
          25 * u,
          fgStroke..strokeWidth = 4.2 * u,
        );
        final hex = Path();
        for (int i = 0; i < 6; i++) {
          final a = (math.pi / 3) * i - math.pi / 2;
          final x = cx + 24 * u * math.cos(a);
          final y = cy + 24 * u * math.sin(a);
          if (i == 0) {
            hex.moveTo(x, y);
          } else {
            hex.lineTo(x, y);
          }
        }
        hex.close();
        canvas.drawPath(hex, accentStroke..strokeWidth = 3.6 * u);
        canvas.drawCircle(Offset(cx, cy), 6.5 * u, accentFill);
        break;

      case EmblemShape.toriiGate:
        canvas.drawLine(
          Offset(35 * u, 33 * u),
          Offset(33 * u, 74 * u),
          fgStroke..strokeWidth = 5.5 * u,
        );
        canvas.drawLine(
          Offset(65 * u, 33 * u),
          Offset(67 * u, 74 * u),
          fgStroke..strokeWidth = 5.5 * u,
        );
        canvas.drawLine(
          Offset(28 * u, 44 * u),
          Offset(72 * u, 44 * u),
          fgStroke..strokeWidth = 4.5 * u,
        );
        final topBeam = Path()
          ..moveTo(22 * u, 30 * u)
          ..quadraticBezierTo(cx, 35 * u, 78 * u, 30 * u);
        canvas.drawPath(topBeam, accentStroke..strokeWidth = 6.5 * u);
        canvas.drawLine(
          Offset(cx, 34 * u),
          Offset(cx, 44 * u),
          accentStroke..strokeWidth = 4.2 * u,
        );
        break;

      case EmblemShape.kitsuneMask:
        final mask = Path()
          ..moveTo(28 * u, 30 * u)
          ..lineTo(36 * u, 44 * u)
          ..lineTo(64 * u, 44 * u)
          ..lineTo(72 * u, 30 * u)
          ..lineTo(72 * u, 56 * u)
          ..quadraticBezierTo(cx, 78 * u, 28 * u, 56 * u)
          ..close();
        canvas.drawPath(mask, fgStroke..strokeWidth = 4.8 * u);
        canvas.drawLine(
          Offset(38 * u, 54 * u),
          Offset(45 * u, 57 * u),
          accentStroke..strokeWidth = 4.6 * u,
        );
        canvas.drawLine(
          Offset(62 * u, 54 * u),
          Offset(55 * u, 57 * u),
          accentStroke..strokeWidth = 4.6 * u,
        );
        canvas.drawCircle(Offset(cx, 66 * u), 3.0 * u, accentFill);
        break;

      case EmblemShape.capsuleOrb:
        if (isGolden) {
          final topDome = Path()
            ..addArc(
              Rect.fromCircle(center: Offset(cx, cy), radius: 22 * u),
              math.pi,
              math.pi,
            );
          canvas.drawPath(
            topDome,
            accentFill,
          );
        }
        canvas.drawCircle(
          Offset(cx, cy),
          25 * u,
          fgStroke..strokeWidth = 5.0 * u,
        );
        canvas.drawLine(
          Offset(25 * u, cy),
          Offset(42 * u, cy),
          fgStroke..strokeWidth = 4.8 * u,
        );
        canvas.drawLine(
          Offset(58 * u, cy),
          Offset(75 * u, cy),
          fgStroke..strokeWidth = 4.8 * u,
        );
        canvas.drawCircle(
          Offset(cx, cy),
          8.5 * u,
          fgStroke..strokeWidth = 4.8 * u,
        );
        canvas.drawCircle(Offset(cx, cy), 4.0 * u, accentFill);
        break;

      case EmblemShape.soulMask:
        final oval = Path()
          ..addOval(
            Rect.fromCenter(
              center: Offset(cx, 53 * u),
              width: 42 * u,
              height: 48 * u,
            ),
          );
        canvas.drawPath(oval, fgStroke..strokeWidth = 4.8 * u);
        final lHorn = Path()
          ..moveTo(35 * u, 36 * u)
          ..quadraticBezierTo(25 * u, 28 * u, 28 * u, 19 * u);
        final rHorn = Path()
          ..moveTo(65 * u, 36 * u)
          ..quadraticBezierTo(75 * u, 28 * u, 72 * u, 19 * u);
        canvas.drawPath(lHorn, fgStroke..strokeWidth = 5.0 * u);
        canvas.drawPath(rHorn, fgStroke..strokeWidth = 5.0 * u);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(40 * u, 53 * u),
            width: 10 * u,
            height: 6 * u,
          ),
          accentFill,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(60 * u, 53 * u),
            width: 10 * u,
            height: 6 * u,
          ),
          accentFill,
        );
        break;

      case EmblemShape.mechaVisor:
        final vFin = Path()
          ..moveTo(23 * u, 30 * u)
          ..lineTo(cx, 48 * u)
          ..lineTo(77 * u, 30 * u);
        canvas.drawPath(vFin, fgStroke..strokeWidth = 5.2 * u);
        canvas.drawLine(
          Offset(cx, 48 * u),
          Offset(cx, 60 * u),
          fgStroke..strokeWidth = 4.8 * u,
        );
        final visor = Path()
          ..moveTo(27 * u, 56 * u)
          ..lineTo(44 * u, 60 * u)
          ..lineTo(42 * u, 69 * u)
          ..lineTo(29 * u, 66 * u)
          ..close();
        final visorR = Path()
          ..moveTo(73 * u, 56 * u)
          ..lineTo(56 * u, 60 * u)
          ..lineTo(58 * u, 69 * u)
          ..lineTo(71 * u, 66 * u)
          ..close();
        canvas.drawPath(visor, accentFill);
        canvas.drawPath(visorR, accentFill);
        break;
    }

    if (isGolden) {
      // Animated diagonal metallic glint sweep across golden supporter emblem
      final sweep = -0.6 + animationProgress * 2.2;
      final glintPaint = Paint()
        ..blendMode = BlendMode.srcATop
        ..shader = ui.Gradient.linear(
          Offset(size.width * (sweep - 0.35), 0),
          Offset(size.width * (sweep + 0.35), size.height),
          [
            Colors.transparent,
            const Color(0xFFFFFBEB).withValues(alpha: 0.38),
            Colors.transparent,
          ],
          const [0.0, 0.5, 1.0],
        );
      canvas.drawRect(rect, glintPaint);
    }
  }

  @override
  bool shouldRepaint(covariant EmblemPresetPainter oldDelegate) =>
      oldDelegate.preset.id != preset.id ||
      oldDelegate.isGolden != isGolden ||
      (oldDelegate.animationProgress - animationProgress).abs() > 0.002;
}
