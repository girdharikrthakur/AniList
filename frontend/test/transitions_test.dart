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
}
