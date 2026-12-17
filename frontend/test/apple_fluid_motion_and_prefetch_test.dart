import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/services/app_background_manager.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/main.dart';

void main() {
  test('AppScrollBehavior adapts scroll physics via PlatformGuard (Clamping on Android, Bouncing on iOS/Desktop)', () {
    const behavior = AppScrollBehavior();
    final BuildContext context = _MockBuildContext();

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final androidPhysics = behavior.getScrollPhysics(context);
      expect(androidPhysics, isA<ClampingScrollPhysics>());
      expect((androidPhysics as ClampingScrollPhysics).parent,
          isA<AlwaysScrollableScrollPhysics>());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final iosPhysics = behavior.getScrollPhysics(context);
      expect(iosPhysics, isA<BouncingScrollPhysics>());
      expect((iosPhysics as BouncingScrollPhysics).parent,
          isA<AlwaysScrollableScrollPhysics>());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('AppBackgroundManager handles moveToBackground gracefully without throw',
      () async {
    await expectLater(AppBackgroundManager.moveToBackground(), completes);
  });

  testWidgets('AniPressable squishes smoothly on touch down and springs back',
      (tester) async {
    bool tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AniPressable(
              onTap: () => tapped = true,
              scaleDown: 0.965,
              child: const SizedBox(
                width: 100,
                height: 100,
                child: Text('Press Me'),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Press Me'), findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(find.text('Press Me')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));

    // Verify ScaleTransition inside AniPressable is scaling down
    final scaleFinder = find.descendant(
      of: find.byType(AniPressable),
      matching: find.byType(ScaleTransition),
    );
    expect(scaleFinder, findsOneWidget);
    final ScaleTransition scaleTransition = tester.widget(scaleFinder);
    expect(scaleTransition.scale.value, lessThan(1.0));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(tapped, isTrue);
    expect(scaleTransition.scale.value, equals(1.0));
  });

  testWidgets('buildAniTabTransition applies Apple iOS default curve and scale',
      (tester) async {
    final animCtrl = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 200),
    );
    addTearDown(animCtrl.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => buildAniTabTransition(
              context: ctx,
              animation: animCtrl,
              child: const Text('Tab Content'),
            ),
          ),
        ),
      ),
    );

    animCtrl.forward();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Tab Content'), findsOneWidget);
    final tabScaleFinder = find.ancestor(
      of: find.text('Tab Content'),
      matching: find.byType(ScaleTransition),
    );
    expect(tabScaleFinder, findsWidgets);
    final tabFadeFinder = find.ancestor(
      of: find.text('Tab Content'),
      matching: find.byType(FadeTransition),
    );
    expect(tabFadeFinder, findsWidgets);

    await tester.pumpAndSettle();
  });
}

class _MockBuildContext extends Fake implements BuildContext {}
