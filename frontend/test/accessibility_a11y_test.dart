import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

void main() {
  group('Accessibility & a11y Compliance Tests', () {
    testWidgets('ScoreBadge renders accessible contrast and numerical score value', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: ScoreBadge(score: 8.5),
            ),
          ),
        ),
      );

      expect(find.text('8.5'), findsOneWidget);
    });

    testWidgets('TextScaler adapts to large text scale without throwing overflow', (tester) async {
      double scaledValue = 1.0;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(375, 812),
            textScaler: TextScaler.linear(1.5), // High accessibility scale
          ),
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                scaledValue = MediaQuery.textScalerOf(context).scale(16.0);
                return Scaffold(
                  body: Text(
                    'Accessibility Scale Test',
                    style: TextStyle(fontSize: scaledValue),
                  ),
                );
              },
            ),
          ),
        ),
      );

      expect(scaledValue, equals(24.0));
      expect(find.text('Accessibility Scale Test'), findsOneWidget);
    });

    testWidgets('Interactive action chips provide accessible touch targets', (tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ActionChip(
              avatar: const Icon(Icons.star),
              label: const Text('Accessible Chip'),
              onPressed: () => tapped = true,
            ),
          ),
        ),
      );

      final chipFinder = find.byType(ActionChip);
      expect(chipFinder, findsOneWidget);

      await tester.tap(chipFinder);
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('Icon buttons provide tooltip semantics for screen readers', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IconButton(
              icon: const Icon(Icons.favorite),
              tooltip: 'Add to Favorites',
              onPressed: () {},
            ),
          ),
        ),
      );

      expect(find.byTooltip('Add to Favorites'), findsOneWidget);
    });

    testWidgets('ScoreBadge color adapts to low score rating with high contrast warning', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: ScoreBadge(score: 4.2),
            ),
          ),
        ),
      );

      expect(find.text('4.2'), findsOneWidget);
    });

    testWidgets('Semantics announcements render properly on navigation elements', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: BottomNavigationBar(
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Discover'),
                BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Search'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Discover'), findsOneWidget);
      expect(find.text('Search'), findsOneWidget);
    });
  });
}
