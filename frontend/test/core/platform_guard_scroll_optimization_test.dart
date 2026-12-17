import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/ani_scroll_controller.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/scroll_activity_guard.dart';
import 'package:anitrack/main.dart';
import 'package:anitrack/shared/design_system/ani_bottom_sheet.dart';
import 'package:anitrack/shared/widgets/ani_horizontal_scroll_arrows.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class _MockContext extends BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('PlatformGuard scroll & raster optimizations', () {
    test('enforces Android-specific guards when TargetPlatform is android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        expect(PlatformGuard.isAndroid, isTrue);
        expect(PlatformGuard.isMobileTouch, isTrue);
        expect(PlatformGuard.allowInScrollBackdropBlur, isFalse);
        expect(PlatformGuard.allowPersistentChromeBlur, isFalse);
        expect(PlatformGuard.allowModalBackdropBlur, isTrue);
        expect(PlatformGuard.showHorizontalScrollArrows, isFalse);
        expect(PlatformGuard.enableHoverEffects, isFalse);
        expect(PlatformGuard.cardClipBehavior, equals(Clip.hardEdge));
        expect(
          PlatformGuard.resolvedBlurClipBehavior(hasBackdropBlur: true),
          equals(Clip.antiAlias),
        );
        expect(
          PlatformGuard.resolvedBlurClipBehavior(hasBackdropBlur: false),
          equals(Clip.hardEdge),
        );
        expect(PlatformGuard.resolvedBlurSigma(12.0), equals(8.0));
        expect(
          PlatformGuard.resolvedBlurSigma(14.0, isOverlayOrChrome: true),
          equals(8.0),
        );
        expect(
          PlatformGuard.resolvedMobileCacheViewportFactor(0.65),
          equals(1.25),
        );
        expect(
          PlatformGuard.networkImageFadeDuration(
            const Duration(milliseconds: 220),
          ),
          equals(const Duration(milliseconds: 120)),
        );
        expect(
          PlatformGuard.scrollPhysics(),
          isA<ClampingScrollPhysics>(),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('AppScrollBehavior uses ClampingScrollPhysics on Android and BouncingScrollPhysics on iOS', () {
      const behavior = AppScrollBehavior();
      final context = _MockContext();

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final physics = behavior.getScrollPhysics(context);
        expect(physics, isA<ClampingScrollPhysics>());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final physics = behavior.getScrollPhysics(context);
        expect(physics, isA<BouncingScrollPhysics>());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets(
      'GlassContainer skips live BackdropFilter inside scrollable views on Android while keeping overlay blur and Clip.antiAlias',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme(
                glassmorphismEnabled: true,
                glassTransparency: 0.48,
              ),
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      GlassContainer(
                        tier: GlassSurfaceTier.primary,
                        child: Text('Scrolling Primary Card'),
                      ),
                      GlassContainer(
                        tier: GlassSurfaceTier.overlay,
                        child: Text('Overlay Surface'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pump();

          expect(find.byType(BackdropFilter), findsOneWidget);
          final clips = tester.widgetList<ClipRRect>(find.byType(ClipRRect)).toList();
          expect(clips.length, equals(2));
          expect(clips[0].clipBehavior, equals(Clip.hardEdge));
          expect(clips[1].clipBehavior, equals(Clip.antiAlias));
          expect(
            find.descendant(
              of: find.byType(BackdropFilter),
              matching: find.text('Overlay Surface'),
            ),
            findsOneWidget,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'AniHorizontalScrollArrows omits desktop arrow overlays on Android',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 300,
                  height: 100,
                  child: AniHorizontalScrollArrows(
                    builder: (_, controller) => ListView.builder(
                      controller: controller,
                      scrollDirection: Axis.horizontal,
                      itemCount: 10,
                      itemBuilder: (_, i) => SizedBox(
                        width: 100,
                        height: 80,
                        child: Center(child: Text('Item $i')),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byIcon(Symbols.chevron_left), findsNothing);
          expect(find.byIcon(Symbols.chevron_right), findsNothing);
          expect(find.text('Item 0'), findsOneWidget);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'AniStaggeredItem skips fade/slide wrapper beyond maxStaggerIndex on Android',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          await tester.pumpWidget(
            const MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    AniStaggeredItem(
                      index: 0,
                      child: Text('Initial Mobile Card'),
                    ),
                    AniStaggeredItem(
                      index: 40,
                      child: Text('Far Scrolled Mobile Card'),
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.descendant(
              of: find.widgetWithText(AniStaggeredItem, 'Initial Mobile Card'),
              matching: find.byType(FadeTransition),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.widgetWithText(
                AniStaggeredItem,
                'Far Scrolled Mobile Card',
              ),
              matching: find.byType(FadeTransition),
            ),
            findsNothing,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'GlassCard skips hover wrappers on Android mobile while AniBottomSheet renders frosted BackdropFilter',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.darkTheme(
                glassmorphismEnabled: true,
                glassTransparency: 0.48,
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Column(
                    children: [
                      const GlassCard(child: Text('Static Android Card')),
                      ElevatedButton(
                        onPressed: () => AniBottomSheet.show<void>(
                          context: context,
                          title: 'Sheet Title',
                          child: const Text('Sheet Body'),
                        ),
                        child: const Text('Open Sheet'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          expect(
            find.descendant(
              of: find.byType(GlassCard),
              matching: find.byType(AnimatedScale),
            ),
            findsNothing,
          );
          expect(
            find.descendant(
              of: find.byType(GlassCard),
              matching: find.byType(AnimatedContainer),
            ),
            findsNothing,
          );

          await tester.tap(find.text('Open Sheet'));
          await tester.pumpAndSettle();
          expect(find.text('Sheet Body'), findsOneWidget);
          expect(find.byType(BackdropFilter), findsWidgets);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    test('ScrollActivityGuard tracks active scroll state and settles automatically', () async {
      ScrollActivityGuard.resetForTest();
      expect(ScrollActivityGuard.isScrolling, isFalse);

      ScrollActivityGuard.markScrolling(
        settleDelay: const Duration(milliseconds: 30),
      );
      expect(ScrollActivityGuard.isScrolling, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(ScrollActivityGuard.isScrolling, isFalse);
    });

    test('PlatformGuard uses Clip.hardEdge for cards and right-sizes decode widths', () {
      expect(PlatformGuard.cardClipBehavior, equals(Clip.hardEdge));
      expect(
        PlatformGuard.resolvedBlurClipBehavior(hasBackdropBlur: true),
        equals(Clip.antiAlias),
      );
      expect(
        identical(
          AppSurfaces.cachedBlurFilter(4.0),
          AppSurfaces.cachedBlurFilter(8.0),
        ),
        isTrue,
      );
      expect(
        identical(
          AppSurfaces.cachedBlurFilter(14.0),
          AppSurfaces.cachedBlurFilter(12.0),
        ),
        isTrue,
      );
      expect(
        PlatformGuard.resolvedCardMemCacheWidth(108, compact: true),
        equals(216),
      );
      expect(
        PlatformGuard.resolvedCardMemCacheWidth(160, compact: false),
        equals(320),
      );
    });

    testWidgets(
      'AniScrollController attaches cleanly and ScrollActivityObserver activates on scroll',
      (tester) async {
        ScrollActivityGuard.resetForTest();
        final controller = AniScrollController();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ScrollActivityObserver(
                child: ListView.builder(
                  controller: controller,
                  itemCount: 40,
                  itemExtent: 80,
                  itemBuilder: (_, i) => Text('Row $i'),
                ),
              ),
            ),
          ),
        );

        expect(ScrollActivityGuard.isScrolling, isFalse);
        await tester.drag(find.byType(ListView), const Offset(0, -250));
        await tester.pump();
        expect(ScrollActivityGuard.isScrolling, isTrue);

        await tester.pump(const Duration(milliseconds: 200));
        ScrollActivityGuard.resetForTest();
        expect(ScrollActivityGuard.isScrolling, isFalse);
      },
    );

    testWidgets(
      'AniScrollController smoothly scrolls desktop mouse-wheel PointerScrollEvent to target offset',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        try {
          ScrollActivityGuard.resetForTest();
          final controller = AniScrollController();
          addTearDown(controller.dispose);

          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 400,
                  height: 400,
                  child: ListView.builder(
                    controller: controller,
                    itemCount: 40,
                    itemExtent: 80,
                    itemBuilder: (_, i) => Text('Row $i'),
                  ),
                ),
              ),
            ),
          );

          expect(controller.offset, equals(0.0));
          final center = tester.getCenter(find.byType(ListView));
          tester.binding.handlePointerEvent(
            PointerScrollEvent(
              position: center,
              scrollDelta: const Offset(0, 120),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 16));
          expect(controller.offset, greaterThan(0.0));
          expect(controller.offset, lessThan(120.0));

          // Second notch while still gliding accumulates cleanly to 240 px.
          tester.binding.handlePointerEvent(
            PointerScrollEvent(
              position: center,
              scrollDelta: const Offset(0, 120),
            ),
          );
          await tester.pumpAndSettle();
          expect(controller.offset, closeTo(240.0, 1.0));
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });
}
