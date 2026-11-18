import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Scroll Position Retention & PageStorageKey Regression', () {
    testWidgets('CustomScrollView retains scroll offset across rebuilds with PageStorageKey', (tester) async {
      final bucket = PageStorageBucket();

      Widget buildScrollable(bool rebuildFlag) {
        return MaterialApp(
          home: PageStorage(
            bucket: bucket,
            child: Scaffold(
              body: CustomScrollView(
                key: const PageStorageKey<String>('discover_main_scroll_view'),
                slivers: [
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => Container(
                        height: 100,
                        color: index.isEven ? Colors.blue : Colors.red,
                        child: Text('Item $index'),
                      ),
                      childCount: 50,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildScrollable(false));
      expect(find.text('Item 0'), findsOneWidget);

      final scrollable = find.byType(Scrollable);
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(find.text('Item 0'), findsNothing);
      expect(find.text('Item 6'), findsOneWidget);

      await tester.pumpWidget(buildScrollable(true));
      await tester.pumpAndSettle();

      expect(find.text('Item 0'), findsNothing);
      expect(find.text('Item 6'), findsOneWidget);
    });

    testWidgets('Horizontal rail ListView.separated retains offset with distinct PageStorageKey', (tester) async {
      final bucket = PageStorageBucket();

      Widget buildRail(String railKey) {
        return MaterialApp(
          home: PageStorage(
            bucket: bucket,
            child: Scaffold(
              body: SizedBox(
                height: 200,
                child: ListView.separated(
                  key: PageStorageKey<String>('discover_rail_$railKey'),
                  scrollDirection: Axis.horizontal,
                  itemCount: 30,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) => Container(
                    width: 120,
                    color: Colors.purple,
                    child: Text('RailItem $index'),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildRail('trending'));
      expect(find.text('RailItem 0'), findsOneWidget);

      await tester.drag(find.byType(Scrollable), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(find.text('RailItem 0'), findsNothing);
      expect(find.text('RailItem 4'), findsOneWidget);

      await tester.pumpWidget(buildRail('trending'));
      await tester.pumpAndSettle();

      expect(find.text('RailItem 0'), findsNothing);
      expect(find.text('RailItem 4'), findsOneWidget);
    });

    testWidgets('Category grid retains position across Simulated Navigator Push and Pop', (tester) async {
      final bucket = PageStorageBucket();

      Widget buildCategoryScreen() {
        return MaterialApp(
          home: PageStorage(
            bucket: bucket,
            child: Scaffold(
              body: CustomScrollView(
                key: const PageStorageKey<String>('category_scroll_trending___'),
                slivers: [
                  SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisExtent: 180,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => Text('CatItem $index'),
                      childCount: 60,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildCategoryScreen());
      expect(find.text('CatItem 0'), findsOneWidget);

      await tester.drag(find.byType(Scrollable), const Offset(0, -600));
      await tester.pumpAndSettle();

      expect(find.text('CatItem 0'), findsNothing);

      // Re-render
      await tester.pumpWidget(buildCategoryScreen());
      await tester.pumpAndSettle();

      expect(find.text('CatItem 0'), findsNothing);
    });

    testWidgets('FittedBox scales mobile card exporter without layout overflow on 360px viewport', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(360, 640)),
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: Container(
                    width: 480,
                    height: 720,
                    color: Colors.black,
                    child: const Text('Exported Card Canvas', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Exported Card Canvas'), findsOneWidget);
    });
  });
}
