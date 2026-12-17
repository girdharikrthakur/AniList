import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/anime_detail/models/voice_actor_model.dart';
import 'package:anitrack/features/anime_detail/providers/voice_actor_provider.dart';
import 'package:anitrack/features/anime_detail/screens/voice_actor_detail_screen.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';
import 'package:anitrack/features/upcoming/providers/upcoming_provider.dart';
import 'package:anitrack/features/upcoming/screens/upcoming_anime_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/minimalist_loading_screen.dart';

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

  testWidgets('ShimmerAnimeCard matches AnimeCard.computeHeight across compact and standard widths',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ShimmerAnimeCard(width: 110),
                ShimmerAnimeCard(width: 164),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final compactSize = tester.getSize(find.byType(ShimmerAnimeCard).at(0));
    final standardSize = tester.getSize(find.byType(ShimmerAnimeCard).at(1));
    expect(compactSize.height, closeTo(AnimeCard.computeHeight(cardWidth: 110), 0.5));
    expect(standardSize.height, closeTo(AnimeCard.computeHeight(cardWidth: 164), 0.5));
  });

  testWidgets('ShimmerCompactAnimeGrid mirrors WatchlistScreen compact list/grid and poster grid',
      (tester) async {
    const mobile = Size(390, 844);
    await tester.binding.setSurfaceSize(mobile);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapAtSize(
        mobile,
        ThemeData.dark(useMaterial3: true),
        const ShimmerCompactAnimeGrid(count: 4, isPosterGrid: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ShimmerCompactAnimeCard), findsWidgets);
    expect(find.byType(ShimmerAnimeCard), findsNothing);

    await tester.pumpWidget(
      wrapAtSize(
        mobile,
        ThemeData.dark(useMaterial3: true),
        const ShimmerCompactAnimeGrid(count: 4, isPosterGrid: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ShimmerAnimeCard), findsWidgets);
    expect(find.byType(ShimmerCompactAnimeCard), findsNothing);

    const tablet = Size(768, 1024);
    await tester.binding.setSurfaceSize(tablet);
    await tester.pumpWidget(
      wrapAtSize(
        tablet,
        ThemeData.dark(useMaterial3: true),
        const ShimmerCompactAnimeGrid(count: 4, isPosterGrid: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ShimmerCompactAnimeCard), findsWidgets);
    expect(find.byType(ShimmerAnimeCard), findsNothing);
  });

  testWidgets('ShimmerScheduleGrid mirrors AiringScheduleScreen column counts and horizontal cards',
      (tester) async {
    const mobile = Size(390, 844);
    await tester.binding.setSurfaceSize(mobile);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      wrapAtSize(
        mobile,
        ThemeData.dark(useMaterial3: true),
        const ShimmerScheduleGrid(count: 4),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final mobileGrid = tester.widget<GridView>(find.byType(GridView));
    final mobileDelegate =
        mobileGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(mobileDelegate.crossAxisCount, 1);
    expect(find.byType(ShimmerAnimeCard), findsNothing);

    const tablet = Size(768, 1024);
    await tester.binding.setSurfaceSize(tablet);
    await tester.pumpWidget(
      wrapAtSize(
        tablet,
        ThemeData.dark(useMaterial3: true),
        const ShimmerScheduleGrid(count: 4),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final tabletGrid = tester.widget<GridView>(find.byType(GridView));
    final tabletDelegate =
        tabletGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(tabletDelegate.crossAxisCount, 2);

    const desktop = Size(1280, 900);
    await tester.binding.setSurfaceSize(desktop);
    await tester.pumpWidget(
      wrapAtSize(
        desktop,
        ThemeData.dark(useMaterial3: true),
        const ShimmerScheduleGrid(count: 6),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final desktopGrid = tester.widget<GridView>(find.byType(GridView));
    final desktopDelegate =
        desktopGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(desktopDelegate.crossAxisCount, 3);
  });

  testWidgets('VoiceActorDetailScreen renders structural skeleton while loading',
      (tester) async {
    const desktop = Size(1280, 900);
    await tester.binding.setSurfaceSize(desktop);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceActorDetailProvider('1').overrideWith(
            (ref) => Future<VoiceActorDetailModel>.delayed(
              const Duration(seconds: 5),
              () => const VoiceActorDetailModel(id: 1, nameFull: 'Pending'),
            ),
          ),
        ],
        child: const MaterialApp(
          home: VoiceActorDetailScreen(identifier: '1'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SkeletonSurfaceCard), findsOneWidget);
    expect(find.byType(ShimmerRoleCard), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('UpcomingAnimeScreen renders structural skeleton while loading',
      (tester) async {
    const desktop = Size(1280, 900);
    await tester.binding.setSurfaceSize(desktop);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          upcomingBundleProvider.overrideWith(
            (ref) => Future<UpcomingBundleModel>.delayed(
              const Duration(seconds: 5),
              () => const UpcomingBundleModel(
                heroSlides: [],
                rails: [],
                totalUpcoming: 0,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: UpcomingAnimeScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MinimalistLoadingScreen), findsNothing);
    expect(find.byType(ShimmerHeroSlideshow), findsOneWidget);
    expect(find.byType(ShimmerCardRow), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
  });
}
