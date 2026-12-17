import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('AppTheme configures AniPageTransitionsBuilder across desktop & mobile platforms', () {
    final dark = AppTheme.darkTheme();
    final light = AppTheme.lightTheme();

    expect(
      dark.pageTransitionsTheme.builders[TargetPlatform.windows],
      isA<AniPageTransitionsBuilder>(),
    );
    expect(
      dark.pageTransitionsTheme.builders[TargetPlatform.android],
      isA<AniPageTransitionsBuilder>(),
    );
    expect(
      light.pageTransitionsTheme.builders[TargetPlatform.windows],
      isA<AniPageTransitionsBuilder>(),
    );
  });

  testWidgets('showAniDialog animates dialog open and dismisses cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                showAniDialog<void>(
                  context: context,
                  builder: (_) => const AlertDialog(
                    title: Text('Transition Dialog'),
                    content: Text('Animated open and close'),
                  ),
                );
              },
              child: const Text('Open Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Dialog'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Transition Dialog'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Transition Dialog'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Transition Dialog'), findsNothing);
  });

  testWidgets('AniShellBranchTransition transitions branch index without duplicating GlobalKeys',
      (tester) async {
    final shellKey = GlobalKey();
    int activeIndex = 0;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => setState(() => activeIndex = activeIndex == 0 ? 1 : 0),
                    child: const Text('Switch Tab'),
                  ),
                  AniShellBranchTransition(
                    activeIndex: activeIndex,
                    child: IndexedStack(
                      key: shellKey,
                      index: activeIndex,
                      children: const [
                        Text('Branch Zero'),
                        Text('Branch One'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    expect(find.text('Branch Zero'), findsOneWidget);
    await tester.tap(find.text('Switch Tab'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Branch One'), findsOneWidget);
  });

  testWidgets('AniContentSwitcher crossfades smoothly between keyed selections', (tester) async {
    int selected = 0;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => setState(() => selected = 1),
                    child: const Text('Select B'),
                  ),
                  AniContentSwitcher(
                    child: Text(
                      selected == 0 ? 'Option A' : 'Option B',
                      key: ValueKey(selected),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    expect(find.text('Option A'), findsOneWidget);
    await tester.tap(find.text('Select B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pumpAndSettle();
    expect(find.text('Option B'), findsOneWidget);
    expect(find.text('Option A'), findsNothing);
  });

  testWidgets('showAniModalBottomSheet animates sheet open and dismisses cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                showAniModalBottomSheet<void>(
                  context: context,
                  builder: (_) => Container(
                    color: Colors.black,
                    padding: const EdgeInsets.all(24),
                    child: const Text('Animated Bottom Sheet'),
                  ),
                );
              },
              child: const Text('Open Sheet'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Sheet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Animated Bottom Sheet'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Animated Bottom Sheet'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Animated Bottom Sheet'), findsNothing);
  });

  testWidgets(
      'buildAniPageTransition isolates child with RepaintBoundary and drives secondary depth via compositor transitions',
      (tester) async {
    final primary = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    );
    final secondary = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 240),
    );
    addTearDown(primary.dispose);
    addTearDown(secondary.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => buildAniPageTransition(
              context: context,
              animation: primary,
              secondaryAnimation: secondary,
              child: const Text('Page Underlay'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Page Underlay'), findsOneWidget);
    final boundaryFinder = find.ancestor(
      of: find.text('Page Underlay'),
      matching: find.byType(RepaintBoundary),
    );
    expect(boundaryFinder, findsWidgets);

    final secondaryScaleFinder = find.ancestor(
      of: find.text('Page Underlay'),
      matching: find.byType(ScaleTransition),
    );
    expect(secondaryScaleFinder, findsOneWidget);
    expect(tester.widget<ScaleTransition>(secondaryScaleFinder).scale.value, 1.0);

    secondary.forward();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      tester.widget<ScaleTransition>(secondaryScaleFinder).scale.value,
      lessThan(1.0),
    );

    await tester.pumpAndSettle();
    expect(
      tester.widget<ScaleTransition>(secondaryScaleFinder).scale.value,
      closeTo(0.96, 0.001),
    );
  });

  testWidgets('buildAniRoutePage avoids redundant AmbientGlassSurface when useAmbientGlass is false',
      (tester) async {
    final opaquePage = buildAniRoutePage<void>(
      key: const ValueKey('opaque'),
      useAmbientGlass: false,
      child: const Text('Shell Route Child'),
    );
    final barePage = buildAniRoutePage<void>(
      key: const ValueKey('bare'),
      useAmbientGlass: false,
      opaqueBackdrop: false,
      child: const Text('Detail Route Child'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Column(
            children: [
              opaquePage.child,
              barePage.child,
            ],
          ),
        ),
      ),
    );

    expect(find.text('Shell Route Child'), findsOneWidget);
    expect(find.text('Detail Route Child'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Shell Route Child'),
        matching: find.byType(ColoredBox),
      ),
      findsWidgets,
    );
  });

  testWidgets(
      'AniTransitionSettledGate holds heavy child on placeholder during active route push and reveals on settle',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                Navigator.of(context).push(
                  PageRouteBuilder<void>(
                    transitionDuration: const Duration(milliseconds: 300),
                    pageBuilder: (_, _, _) => Scaffold(
                      body: AniTransitionSettledGate(
                        placeholderBuilder: (_) => const Text('Loading Skeleton'),
                        childBuilder: (_) => const Text('Heavy Settled Body'),
                      ),
                    ),
                    transitionsBuilder: (ctx, a, sa, c) => buildAniPageTransition(
                      context: ctx,
                      animation: a,
                      secondaryAnimation: sa,
                      child: c,
                    ),
                  ),
                );
              },
              child: const Text('Push Detail'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Push Detail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    // Mid-transition: placeholder is rendered while heavy body stays gated.
    expect(find.text('Loading Skeleton'), findsOneWidget);
    expect(find.text('Heavy Settled Body'), findsNothing);

    await tester.pumpAndSettle();

    // After route animation finishes, heavy body renders cleanly with no pending timers.
    expect(find.text('Heavy Settled Body'), findsOneWidget);
    expect(find.text('Loading Skeleton'), findsNothing);
  });

  testWidgets('AniStaggeredItem cascades at least 32 cards smoothly (maxStaggerIndex >= 32)',
      (tester) async {
    const item = AniStaggeredItem(
      index: 31,
      child: Text('Staggered Card 31'),
    );
    expect(item.maxStaggerIndex, greaterThanOrEqualTo(32));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: item),
      ),
    );

    final fadeFinder = find.descendant(
      of: find.byType(AniStaggeredItem),
      matching: find.byType(FadeTransition),
    );
    expect(tester.widget<FadeTransition>(fadeFinder).opacity.value, equals(0.0));

    // At 300ms, index 31 should still be waiting for its staggered delay (22ms * 31 = 682ms)
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<FadeTransition>(fadeFinder).opacity.value, equals(0.0));

    // Advance past 682ms delay so Timer fires, then settle the 340ms entrance curve.
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(tester.widget<FadeTransition>(fadeFinder).opacity.value, equals(1.0));
  });

  testWidgets(
      'AniFrozenBranchContainer disables tickers/focus/pointers and skips relayout on hidden branches across resizes',
      (tester) async {
    int activeIndex = 0;
    double containerWidth = 420.0;
    final List<double> branchZeroWidths = <double>[];
    final List<Widget> branchChildren = <Widget>[
      LayoutBuilder(
        builder: (context, constraints) {
          branchZeroWidths.add(constraints.maxWidth);
          return const Text('Branch Zero');
        },
      ),
      const Text('Branch One'),
    ];

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  Row(
                    children: [
                      TextButton(
                        onPressed: () =>
                            setState(() => activeIndex = activeIndex == 0 ? 1 : 0),
                        child: const Text('Toggle Branch'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => containerWidth = 680.0),
                        child: const Text('Resize Container'),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: containerWidth,
                    height: 300,
                    child: AniFrozenBranchContainer(
                      currentIndex: activeIndex,
                      children: branchChildren,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    expect(branchZeroWidths, equals([420.0]));

    await tester.tap(find.text('Toggle Branch'));
    await tester.pump();

    final branchZeroFinder = find.text('Branch Zero', skipOffstage: false);
    final branchOneFinder = find.text('Branch One', skipOffstage: false);
    expect(TickerMode.valuesOf(tester.element(branchZeroFinder)).enabled, isFalse);
    expect(TickerMode.valuesOf(tester.element(branchOneFinder)).enabled, isTrue);
    expect(
      tester
          .widget<ExcludeFocus>(find.ancestor(
            of: branchZeroFinder,
            matching: find.byType(ExcludeFocus, skipOffstage: false),
          ).first)
          .excluding,
      isTrue,
    );
    expect(
      tester
          .widget<IgnorePointer>(find.ancestor(
            of: branchZeroFinder,
            matching: find.byType(IgnorePointer, skipOffstage: false),
          ).first)
          .ignoring,
      isTrue,
    );

    await tester.tap(find.text('Resize Container'));
    await tester.pump();
    // Offstage branch 0 performs zero relayouts and stays frozen at 420.0 while hidden.
    expect(branchZeroWidths, equals([420.0]));

    await tester.tap(find.text('Toggle Branch'));
    await tester.pump();
    // Returning to branch 0 updates layout immediately to the resized width.
    expect(branchZeroWidths, equals([420.0, 680.0]));
  });

  testWidgets('AniFrozenBranchContainer lazyMount defers building unvisited branches',
      (tester) async {
    int activeIndex = 0;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => setState(() => activeIndex = 1),
                    child: const Text('Open Second Branch'),
                  ),
                  Expanded(
                    child: AniFrozenBranchContainer(
                      currentIndex: activeIndex,
                      lazyMount: true,
                      children: const [
                        Text('Mounted Branch Zero'),
                        Text('Lazy Branch One'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    expect(find.text('Mounted Branch Zero'), findsOneWidget);
    expect(find.text('Lazy Branch One'), findsNothing);

    await tester.tap(find.text('Open Second Branch'));
    await tester.pump();

    expect(find.text('Lazy Branch One', skipOffstage: false), findsOneWidget);
    expect(find.text('Mounted Branch Zero', skipOffstage: false), findsOneWidget);
  });
}
