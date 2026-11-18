import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

void main() {
  Widget wrapAtSize(Size size, ThemeData theme, Widget child) {
    return MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        theme: theme,
        home: Scaffold(body: child),
      ),
    );
  }

  for (final entry in <(String, Size)>[
    ('mobile', const Size(390, 844)),
    ('tablet', const Size(768, 1024)),
    ('desktop', const Size(1280, 900)),
  ]) {
    testWidgets('Container skeletons render without overflow on ${entry.$1}',
        (tester) async {
      await tester.binding.setSurfaceSize(entry.$2);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        wrapAtSize(
          entry.$2,
          ThemeData.dark(useMaterial3: true),
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: const [
                ShimmerHeroSlideshow(height: 250),
                ShimmerCardRow(count: 4),
                ShimmerGrid(count: 6, aspectRatio: 0.48),
                SizedBox(height: 220, child: ShimmerCompactAnimeGrid(count: 4)),
                SizedBox(height: 320, child: ShimmerScheduleGrid(count: 4)),
                SizedBox(height: 420, child: ShimmerPostFeed()),
                ShimmerProfileStatsCard(),
                ShimmerAdminOverviewSkeleton(),
                ShimmerAdminListSkeleton(
                  itemCount: 3,
                  hasThumbnail: true,
                  shrinkWrap: true,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('ShimmerPostDetailPage renders scaffolded article skeleton in light theme',
      (tester) async {
    const desktop = Size(1280, 900);
    await tester.binding.setSurfaceSize(desktop);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: desktop),
        child: MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: const ShimmerPostDetailPage(title: 'Community Post'),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Community Post'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
