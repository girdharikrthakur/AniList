import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/platform_guard.dart';

/// Holds a harmonic two-color ambient accent pair derived from screen or artwork colors.
@immutable
class AmbientPalette {
  final Color primary;
  final Color secondary;

  const AmbientPalette({
    required this.primary,
    required this.secondary,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AmbientPalette &&
            other.primary == primary &&
            other.secondary == secondary);
  }

  @override
  int get hashCode => Object.hash(primary, secondary);
}

/// Optional spotlight artwork URL shown on Discover so the shell backdrop tracks the active slide.
final ambientDiscoverImageUrlProvider = StateProvider<String?>((ref) => null);

/// Optional active status accent color shown on My List so filter tabs subtly tint the backdrop.
final ambientWatchlistTintProvider = StateProvider<Color?>((ref) => null);

/// Extracts and LRU-caches harmonic accent colors from network artwork without blocking the UI thread.
class AmbientImagePaletteCache {
  AmbientImagePaletteCache._();

  static const int _maxEntries = 48;
  static final LinkedHashMap<String, AmbientPalette> _cache = LinkedHashMap();
  static final Map<String, Future<AmbientPalette?>> _inFlight = {};

  static AmbientPalette? getCached(String? url, Brightness brightness) {
    if (url == null || url.trim().isEmpty) return null;
    return _cache['${brightness.name}|$url'];
  }

  @visibleForTesting
  static void clear() {
    _cache.clear();
    _inFlight.clear();
  }

  static Future<AmbientPalette?> resolve(
    String? url, {
    required Brightness brightness,
  }) async {
    final trimmed = url?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;

    final key = '${brightness.name}|$trimmed';
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit;
      return hit;
    }

    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _extractFromNetworkImage(trimmed, brightness).then((palette) {
      _inFlight.remove(key);
      if (palette != null) {
        if (_cache.length >= _maxEntries) {
          _cache.remove(_cache.keys.first);
        }
        _cache[key] = palette;
      }
      return palette;
    }).catchError((Object _) {
      _inFlight.remove(key);
      return null;
    });

    _inFlight[key] = future;
    return future;
  }

  static Future<AmbientPalette?> _extractFromNetworkImage(
    String url,
    Brightness brightness,
  ) async {
    final completer = Completer<ui.Image?>();
    final provider = ResizeImage(
      CachedNetworkImageProvider(
        url,
        cacheManager: AniMediaCacheManager.instance.cacheManager,
      ),
      width: 16,
      height: 16,
      allowUpscaling: false,
    );
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;

    listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) {
          completer.complete(info.image);
        }
      },
      onError: (Object _, StackTrace? _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      },
    );

    stream.addListener(listener);
    final image = await completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        stream.removeListener(listener);
        return null;
      },
    );

    if (image == null) return null;
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (byteData == null) return null;
      return extractPaletteFromRgba(
        byteData.buffer.asUint8List(),
        brightness: brightness,
      );
    } finally {
      image.dispose();
    }
  }

  /// Computes a vibrant dominant + harmonic secondary accent from raw RGBA pixels.
  @visibleForTesting
  static AmbientPalette? extractPaletteFromRgba(
    Uint8List rgba, {
    required Brightness brightness,
  }) {
    if (rgba.length < 4) return null;

    // 12 hue buckets (30 deg each) + fallback neutral tracking
    final hueWeight = List<double>.filled(12, 0);
    final hueR = List<double>.filled(12, 0);
    final hueG = List<double>.filled(12, 0);
    final hueB = List<double>.filled(12, 0);

    var fallbackWeight = 0.0;
    var fallbackR = 0.0;
    var fallbackG = 0.0;
    var fallbackB = 0.0;

    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final a = rgba[i + 3];
      if (a < 96) continue;

      final rInt = rgba[i];
      final gInt = rgba[i + 1];
      final bInt = rgba[i + 2];
      final rn = rInt / 255.0;
      final gn = gInt / 255.0;
      final bn = bInt / 255.0;
      final maxC = rn > gn ? (rn > bn ? rn : bn) : (gn > bn ? gn : bn);
      final minC = rn < gn ? (rn < bn ? rn : bn) : (gn < bn ? gn : bn);
      final lightness = (maxC + minC) * 0.5;

      // Ignore near-black letterbox edges and washed-out pure white glare
      if (lightness < 0.10 || lightness > 0.92) continue;

      final delta = maxC - minC;
      final saturation = delta <= 0.00001
          ? 0.0
          : (lightness > 0.5
              ? delta / (2.0 - maxC - minC)
              : delta / (maxC + minC));
      final r = rInt.toDouble();
      final g = gInt.toDouble();
      final b = bInt.toDouble();

      final midLightnessScore = 1.0 - (lightness - 0.52).abs() * 1.4;
      final chromaticWeight =
          (0.15 + saturation * 2.4) * midLightnessScore.clamp(0.15, 1.0);

      fallbackWeight += 1.0;
      fallbackR += r;
      fallbackG += g;
      fallbackB += b;

      if (saturation >= 0.16 && delta > 0.00001) {
        double hue;
        if (maxC == rn) {
          hue = ((gn - bn) / delta) % 6.0;
        } else if (maxC == gn) {
          hue = ((bn - rn) / delta) + 2.0;
        } else {
          hue = ((rn - gn) / delta) + 4.0;
        }
        hue *= 60.0;
        if (hue < 0) hue += 360.0;
        final bucket = (hue / 30.0).floor().clamp(0, 11);
        hueWeight[bucket] += chromaticWeight;
        hueR[bucket] += r * chromaticWeight;
        hueG[bucket] += g * chromaticWeight;
        hueB[bucket] += b * chromaticWeight;
      }
    }

    var bestBucket = -1;
    var bestWeight = 0.0;
    for (var i = 0; i < 12; i++) {
      if (hueWeight[i] > bestWeight) {
        bestWeight = hueWeight[i];
        bestBucket = i;
      }
    }

    Color primary;
    if (bestBucket >= 0 && bestWeight > 0) {
      primary = Color.fromARGB(
        255,
        (hueR[bestBucket] / bestWeight).round().clamp(0, 255),
        (hueG[bestBucket] / bestWeight).round().clamp(0, 255),
        (hueB[bestBucket] / bestWeight).round().clamp(0, 255),
      );
    } else if (fallbackWeight > 0) {
      primary = Color.fromARGB(
        255,
        (fallbackR / fallbackWeight).round().clamp(0, 255),
        (fallbackG / fallbackWeight).round().clamp(0, 255),
        (fallbackB / fallbackWeight).round().clamp(0, 255),
      );
    } else {
      return null;
    }

    // Pick a secondary accent at least 2 hue buckets (60 deg) away when available
    var secondBucket = -1;
    var secondWeight = 0.0;
    if (bestBucket >= 0) {
      for (var i = 0; i < 12; i++) {
        final dist = (i - bestBucket).abs();
        final circularDist = dist > 6 ? 12 - dist : dist;
        if (circularDist < 2) continue;
        if (hueWeight[i] > secondWeight) {
          secondWeight = hueWeight[i];
          secondBucket = i;
        }
      }
    }

    final primaryNormalized = _calibrateAccentForSurface(primary, brightness);
    Color secondaryNormalized;
    if (secondBucket >= 0 && secondWeight > bestWeight * 0.18) {
      final rawSecond = Color.fromARGB(
        255,
        (hueR[secondBucket] / secondWeight).round().clamp(0, 255),
        (hueG[secondBucket] / secondWeight).round().clamp(0, 255),
        (hueB[secondBucket] / secondWeight).round().clamp(0, 255),
      );
      secondaryNormalized = _calibrateAccentForSurface(rawSecond, brightness);
    } else {
      final hsl = HSLColor.fromColor(primaryNormalized);
      secondaryNormalized = hsl
          .withHue((hsl.hue + 48) % 360.0)
          .toColor();
    }

    return AmbientPalette(
      primary: primaryNormalized,
      secondary: secondaryNormalized,
    );
  }

  static Color _calibrateAccentForSurface(Color color, Brightness brightness) {
    final hsl = HSLColor.fromColor(color);
    final sat = hsl.saturation.clamp(0.42, 0.85);
    final light = brightness == Brightness.dark
        ? hsl.lightness.clamp(0.48, 0.68)
        : hsl.lightness.clamp(0.42, 0.62);
    return hsl.withSaturation(sat).withLightness(light).toColor();
  }
}

/// Paints a subtle, GPU-friendly glassmorphic ambient gradient derived from active screen colors.
class AmbientGlassBackground extends StatefulWidget {
  final Widget child;
  final Color? primaryAccent;
  final Color? secondaryAccent;
  final String? accentImageUrl;
  final Color? baseColor;

  const AmbientGlassBackground({
    super.key,
    required this.child,
    this.primaryAccent,
    this.secondaryAccent,
    this.accentImageUrl,
    this.baseColor,
  });

  @override
  State<AmbientGlassBackground> createState() => _AmbientGlassBackgroundState();
}

class _AmbientGlassBackgroundState extends State<AmbientGlassBackground> {
  AmbientPalette? _extractedPalette;
  String? _lastUrl;
  Brightness? _lastBrightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncImagePalette();
  }

  @override
  void didUpdateWidget(covariant AmbientGlassBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accentImageUrl != widget.accentImageUrl) {
      _syncImagePalette();
    }
  }

  void _syncImagePalette() {
    if (PlatformGuard.isMobileTouch || kIsWeb) return;
    final url = widget.accentImageUrl?.trim();
    final brightness = Theme.of(context).brightness;
    if (url == _lastUrl && brightness == _lastBrightness) return;
    _lastUrl = url;
    _lastBrightness = brightness;

    if (url == null || url.isEmpty) {
      if (_extractedPalette != null) {
        setState(() => _extractedPalette = null);
      }
      return;
    }

    final cached = AmbientImagePaletteCache.getCached(url, brightness);
    if (cached != null) {
      setState(() => _extractedPalette = cached);
      return;
    }

    unawaited(
      AmbientImagePaletteCache.resolve(url, brightness: brightness).then((palette) {
        if (!mounted || _lastUrl != url || _lastBrightness != brightness) return;
        if (palette != _extractedPalette) {
          setState(() => _extractedPalette = palette);
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final resolvedBase = widget.baseColor ?? cs.surface;
    final glassEnabled = AniSurfaceStyle.isGlassEnabled(context);

    if (!glassEnabled) {
      return RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: resolvedBase),
            widget.child,
          ],
        ),
      );
    }

    final isOled = isDark && resolvedBase.toARGB32() == 0xFF000000;
    final isMonochromeTheme = AppColors.isMonochromeColorScheme(cs);

    final primaryOrb = isMonochromeTheme
        ? (isDark ? const Color(0xFFD4D4D4) : const Color(0xFF525252))
        : (widget.primaryAccent ??
            (_extractedPalette != null
                ? Color.lerp(cs.primary, _extractedPalette!.primary, 0.72)!
                : cs.primary));

    final secondaryOrb = isMonochromeTheme
        ? (isDark ? const Color(0xFF737373) : const Color(0xFFA3A3A3))
        : (widget.secondaryAccent ??
            (_extractedPalette != null
                ? Color.lerp(cs.tertiary, _extractedPalette!.secondary, 0.68)!
                : Color.lerp(cs.tertiary, cs.secondary, 0.45)!));

    final double primaryAlpha;
    final double secondaryAlpha;
    final double sheenAlpha;
    if (isOled) {
      primaryAlpha = 0.055;
      secondaryAlpha = 0.038;
      sheenAlpha = 0.018;
    } else if (isDark) {
      primaryAlpha = 0.105;
      secondaryAlpha = 0.075;
      sheenAlpha = 0.032;
    } else {
      primaryAlpha = 0.115;
      secondaryAlpha = 0.085;
      sheenAlpha = 0.28;
    }

    if (PlatformGuard.isMobileTouch || kIsWeb) {
      return Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: resolvedBase),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.75, -0.82),
                      radius: 1.24,
                      colors: [
                        primaryOrb.withValues(alpha: primaryAlpha),
                        primaryOrb.withValues(alpha: primaryAlpha * 0.28),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.48, 1.0],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.84, 0.86),
                      radius: 1.18,
                      colors: [
                        secondaryOrb.withValues(alpha: secondaryAlpha),
                        secondaryOrb.withValues(alpha: secondaryAlpha * 0.24),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: sheenAlpha),
                        Colors.transparent,
                        (isDark ? Colors.black : cs.surfaceContainerLowest)
                            .withValues(alpha: isDark ? 0.14 : 0.08),
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
          widget.child,
        ],
      );
    }

    const transitionDuration = Duration(milliseconds: 520);

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: resolvedBase),
              IgnorePointer(
                child: AnimatedContainer(
                  duration: AniSurfaceStyle.isReducedMotion(context)
                      ? Duration.zero
                      : transitionDuration,
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.78, -0.82),
                      radius: 1.18,
                      colors: [
                        primaryOrb.withValues(alpha: primaryAlpha),
                        primaryOrb.withValues(alpha: primaryAlpha * 0.28),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.48, 1.0],
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: AnimatedContainer(
                  duration: AniSurfaceStyle.isReducedMotion(context)
                      ? Duration.zero
                      : transitionDuration,
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.84, 0.78),
                      radius: 1.12,
                      colors: [
                        secondaryOrb.withValues(alpha: secondaryAlpha),
                        secondaryOrb.withValues(alpha: secondaryAlpha * 0.25),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.46, 1.0],
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: AnimatedContainer(
                  duration: AniSurfaceStyle.isReducedMotion(context)
                      ? Duration.zero
                      : transitionDuration,
                  curve: Curves.easeOutCubic,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white.withValues(alpha: sheenAlpha),
                        Colors.transparent,
                        cs.primary.withValues(alpha: isOled ? 0.014 : 0.025),
                      ],
                      stops: const [0.0, 0.52, 1.0],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// Wraps a shell or pushed route with [AmbientGlassBackground] while making inner [Scaffold]s transparent.
class AmbientGlassSurface extends StatelessWidget {
  final Widget child;
  final Color? primaryAccent;
  final Color? secondaryAccent;
  final String? accentImageUrl;
  final Color? baseColor;

  const AmbientGlassSurface({
    super.key,
    required this.child,
    this.primaryAccent,
    this.secondaryAccent,
    this.accentImageUrl,
    this.baseColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AmbientGlassBackground(
      primaryAccent: primaryAccent,
      secondaryAccent: secondaryAccent,
      accentImageUrl: accentImageUrl,
      baseColor: baseColor ?? theme.colorScheme.surface,
      child: Theme(
        data: theme.copyWith(scaffoldBackgroundColor: Colors.transparent),
        child: child,
      ),
    );
  }
}
