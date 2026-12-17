import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/features/search/screens/search_screen.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/community/widgets/community_desktop_sidebars.dart';
import 'package:anitrack/features/community/widgets/community_filter_bar.dart';
import 'package:anitrack/main.dart' show AppScrollBehavior;
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_grid_delegate.dart';
import 'package:material_symbols_icons/symbols.dart';

void main() {
  Future<void> pumpSearchScreen(WidgetTester tester, Size surfaceSize) async {
    tester.view.physicalSize = surfaceSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(Dio()),
          trendingAnimeProvider.overrideWith((ref) async => <AnimeModel>[]),
          searchDiscoveryProvider.overrideWith(
            (ref) async => const SearchDiscoveryMetadata(
              trendingTerms: ['Frieren', 'Steins;Gate'],
              genres: [
                'Action',
                'Romance',
                'Fantasy',
                'Sci-Fi',
                'Supernatural',
                'Comedy',
                'Mystery',
                'Sports',
                'Slice of Life',
                'Psychological',
                'Thriller',
                'Adventure',
              ],
              popularTags: ['Magic', 'Isekai'],
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'Search bar aligns flush with content sections and renders 2 balanced 6-card genre rows on desktop',
      (tester) async {
    await pumpSearchScreen(tester, const Size(1400, 900));

    final searchFieldFinder = find.byType(TextField);
    final filtersFinder = find.text('Filters');
    final categoryIconFinder = find.byIcon(Symbols.category);
    final gridFinder = find.byType(GridView);

    expect(searchFieldFinder, findsOneWidget);
    expect(filtersFinder, findsOneWidget);
    expect(categoryIconFinder, findsOneWidget);
    expect(gridFinder, findsOneWidget);

    // Search header outer container aligns identically on both horizontal edges with the body GridView
    final searchHeaderFinder = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_SearchHeaderBar',
    );
    expect(searchHeaderFinder, findsOneWidget);
    expect(
      tester.getTopLeft(searchHeaderFinder).dx,
      equals(tester.getTopLeft(gridFinder).dx),
    );
    expect(
      tester.getTopRight(searchHeaderFinder).dx,
      equals(tester.getTopRight(gridFinder).dx),
    );
    expect(
      tester.getTopLeft(categoryIconFinder).dx,
      equals(tester.getTopLeft(gridFinder).dx),
    );

    // All 12 genres must appear in 2 balanced rows of 6 on desktop (>= 980px width)
    const row1Genres = [
      'Action',
      'Romance',
      'Fantasy',
      'Sci-Fi',
      'Supernatural',
      'Comedy',
    ];
    const row2Genres = [
      'Mystery',
      'Sports',
      'Slice of Life',
      'Psychological',
      'Thriller',
      'Adventure',
    ];

    Finder genreInGrid(String name) =>
        find.descendant(of: gridFinder, matching: find.text(name));

    final row1Y = tester.getTopLeft(genreInGrid(row1Genres.first)).dy;
    for (final name in row1Genres) {
      expect(tester.getTopLeft(genreInGrid(name)).dy, closeTo(row1Y, 0.5));
    }

    final row2Y = tester.getTopLeft(genreInGrid(row2Genres.first)).dy;
    expect(row2Y, greaterThan(row1Y));
    for (final name in row2Genres) {
      expect(tester.getTopLeft(genreInGrid(name)).dy, closeTo(row2Y, 0.5));
    }
  });

  testWidgets('Explore by Genre adapts to 4 columns x 3 rows on medium widths',
      (tester) async {
    await pumpSearchScreen(tester, const Size(760, 900));

    final gridFinder = find.byType(GridView);
    expect(gridFinder, findsOneWidget);

    Finder genreInGrid(String name) =>
        find.descendant(of: gridFinder, matching: find.text(name));

    // Row 1: Action, Romance, Fantasy, Sci-Fi
    // Row 2: Supernatural, Comedy, Mystery, Sports
    // Row 3: Slice of Life, Psychological, Thriller, Adventure
    final r1Y = tester.getTopLeft(genreInGrid('Action')).dy;
    final r2Y = tester.getTopLeft(genreInGrid('Supernatural')).dy;
    final r3Y = tester.getTopLeft(genreInGrid('Slice of Life')).dy;

    expect(r2Y, greaterThan(r1Y));
    expect(r3Y, greaterThan(r2Y));
    expect(tester.getTopLeft(genreInGrid('Sci-Fi')).dy, closeTo(r1Y, 0.5));
    expect(tester.getTopLeft(genreInGrid('Sports')).dy, closeTo(r2Y, 0.5));
    expect(tester.getTopLeft(genreInGrid('Adventure')).dy, closeTo(r3Y, 0.5));
  });

  testWidgets('Search bar accepts long anime titles (>60 chars) and caps typing at 200 chars',
      (tester) async {
    await pumpSearchScreen(tester, const Size(1400, 900));

    final searchFieldFinder = find.byType(TextField);
    expect(searchFieldFinder, findsOneWidget);

    const longTitle = 'Full Clearing Another World under a Goddess with Zero Believers';
    await tester.enterText(searchFieldFinder, longTitle);
    await tester.pump();
    final tfAfterTitle = tester.widget<TextField>(searchFieldFinder);
    expect(tfAfterTitle.controller!.text, equals(longTitle));
    expect(tfAfterTitle.controller!.text.length, equals(63));

    final overLimit = 'A' * 250;
    await tester.enterText(searchFieldFinder, overLimit);
    await tester.pump();
    final tfAfterCap = tester.widget<TextField>(searchFieldFinder);
    expect(tfAfterCap.controller!.text.length, equals(SearchNotifier.maxQueryLength));
    expect(SearchNotifier.normalizeQuery(overLimit).length, equals(SearchNotifier.maxQueryLength));
  });

  testWidgets(
      'Idle discovery sections render equal-width aligned grids and Show more/less past 2 lines on desktop & mobile',
      (tester) async {
    Future<void> pumpRichDiscovery(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(size),
          overrides: [
            dioProvider.overrideWithValue(Dio()),
            trendingAnimeProvider.overrideWith((ref) async => <AnimeModel>[]),
            searchDiscoveryProvider.overrideWith(
              (ref) async => SearchDiscoveryMetadata(
                trendingTerms: const ['Frieren', 'Steins;Gate', 'One Piece', 'Naruto', 'Bleach', 'Gintama'],
                genres: const ['Action', 'Romance', 'Fantasy', 'Sci-Fi'],
                popularTags: List.generate(18, (i) => 'Tag ${i + 1}'),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme(),
            home: const SearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // 1. Desktop (1400x900): 6-col tag grid caps at 12 items (2 rows) and shows "Show more (+6)"
    await pumpRichDiscovery(const Size(1400, 900));
    expect(find.text('Tag 1'), findsOneWidget);
    expect(find.text('Tag 12'), findsOneWidget);
    expect(find.text('Tag 13'), findsNothing);
    expect(find.text('Show more (+6)'), findsOneWidget);

    // Column alignment & equal flexible widths in Row 1 and Row 2
    final tag1Chip = find.ancestor(of: find.text('Tag 1'), matching: find.byType(AniFilterChip));
    final tag2Chip = find.ancestor(of: find.text('Tag 2'), matching: find.byType(AniFilterChip));
    final tag7Chip = find.ancestor(of: find.text('Tag 7'), matching: find.byType(AniFilterChip));
    expect(tester.getSize(tag1Chip).width, closeTo(tester.getSize(tag2Chip).width, 1.0));
    expect(tester.getTopLeft(tag1Chip).dx, closeTo(tester.getTopLeft(tag7Chip).dx, 1.0));

    // Tap Show more -> expands all 18 tags and switches to Show less, then collapse back
    await tester.ensureVisible(find.text('Show more (+6)'));
    await tester.tap(find.text('Show more (+6)'));
    await tester.pumpAndSettle();
    expect(find.text('Tag 18'), findsOneWidget);
    expect(find.text('Show less'), findsOneWidget);

    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(find.text('Tag 13'), findsNothing);
    expect(find.text('Show more (+6)'), findsOneWidget);

    // 2. Mobile (360x800): Trending (6 items in 2-col grid) caps at 4 items (2 lines) with Show more (+2)
    await pumpRichDiscovery(const Size(360, 800));
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Naruto'), findsOneWidget);
    expect(find.text('Bleach'), findsNothing);
    expect(find.text('Show more (+2)'), findsOneWidget);

    // Tags on 360px mobile also cap at 2 lines (4 items) -> Show more (+14)
    expect(find.text('Tag 4'), findsOneWidget);
    expect(find.text('Tag 5'), findsNothing);
    expect(find.text('Show more (+14)'), findsOneWidget);
  });

  testWidgets('SearchScreen results grid renders 3 cards per row on mobile (360x800)',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(Dio()),
          trendingAnimeProvider.overrideWith((ref) async => <AnimeModel>[]),
          searchProvider.overrideWith((ref) => _LoadedSearchNotifier(ref)),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sliverGrid = tester.widget<SliverGrid>(find.byType(SliverGrid));
    final delegate =
        sliverGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, equals(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SearchScreen input resists mouse and touch horizontal spring dragging under AppScrollBehavior',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(Dio()),
          trendingAnimeProvider.overrideWith((ref) async => <AnimeModel>[]),
          searchDiscoveryProvider.overrideWith(
            (ref) async => const SearchDiscoveryMetadata(
              trendingTerms: ['Frieren'],
              genres: ['Action'],
              popularTags: ['Fantasy'],
            ),
          ),
        ],
        child: MaterialApp(
          scrollBehavior: const AppScrollBehavior(),
          theme: AppTheme.darkTheme(),
          home: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchFieldFinder = find.byType(TextField);
    expect(searchFieldFinder, findsOneWidget);
    await tester.enterText(searchFieldFinder, 'Beheneko');
    await tester.pump();

    final editableFinder = find.byType(EditableText);
    final editableWidget = tester.widget<EditableText>(editableFinder);
    expect(editableWidget.scrollPhysics, isA<ClampingScrollPhysics>());

    final inputScrollableFinder = find.descendant(
      of: editableFinder,
      matching: find.byType(Scrollable),
    );
    final scrollableState =
        tester.state<ScrollableState>(inputScrollableFinder.first);
    expect(scrollableState.position.physics, isA<ClampingScrollPhysics>());
    expect(
      scrollableState.position.physics.runtimeType.toString(),
      isNot(contains('BouncingScrollPhysics')),
    );

    final decorator = tester.widget<InputDecorator>(find.byType(InputDecorator));
    expect(decorator.decoration.filled, isFalse);
    expect(decorator.decoration.border, InputBorder.none);
    expect(decorator.decoration.enabledBorder, InputBorder.none);
    expect(decorator.decoration.focusedBorder, InputBorder.none);
    expect(decorator.decoration.disabledBorder, InputBorder.none);

    final center = tester.getCenter(editableFinder);
    // Mouse horizontal drag must not pan short text inside EditableText.
    final mouseDrag = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await mouseDrag.moveBy(const Offset(120, 0));
    await tester.pump();
    expect(scrollableState.position.pixels, equals(0.0));
    await mouseDrag.moveBy(const Offset(-240, 0));
    await tester.pump();
    expect(scrollableState.position.pixels, equals(0.0));
    await mouseDrag.up();
    await tester.pumpAndSettle();
    expect(scrollableState.position.pixels, equals(0.0));

    // Touch horizontal drag on short text must also stay clamped at 0.0.
    final touchDrag = await tester.startGesture(
      center,
      kind: PointerDeviceKind.touch,
    );
    await touchDrag.moveBy(const Offset(120, 0));
    await tester.pump();
    expect(scrollableState.position.pixels, equals(0.0));
    await touchDrag.up();
    await tester.pumpAndSettle();
    expect(scrollableState.position.pixels, equals(0.0));
  });

  testWidgets(
      'AniTextField and AppScrollBehavior fallback enforce clamping physics and full borderless decoration',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const AppScrollBehavior(),
        theme: AppTheme.darkTheme(),
        home: Scaffold(
          body: Column(
            children: [
              const SizedBox(
                width: 420,
                child: AniTextField(
                  initialValue: 'Beheneko',
                  hintText: 'Search anime...',
                  readOnly: true,
                ),
              ),
              SizedBox(
                width: 420,
                child: TextField(
                  controller: TextEditingController(text: 'Beheneko'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final aniFieldFinder = find.byType(AniTextField);
    final aniEditableFinder = find.descendant(
      of: aniFieldFinder,
      matching: find.byType(EditableText),
    );
    final aniScrollable = tester.state<ScrollableState>(
      find.descendant(of: aniEditableFinder, matching: find.byType(Scrollable)),
    );
    expect(aniScrollable.position.physics, isA<ClampingScrollPhysics>());

    final aniDecorator = tester.widget<InputDecorator>(
      find.descendant(
        of: aniFieldFinder,
        matching: find.byType(InputDecorator),
      ),
    );
    expect(aniDecorator.decoration.filled, isFalse);
    expect(aniDecorator.decoration.border, InputBorder.none);
    expect(aniDecorator.decoration.enabledBorder, InputBorder.none);
    expect(aniDecorator.decoration.focusedBorder, InputBorder.none);
    expect(aniDecorator.decoration.disabledBorder, InputBorder.none);

    final mouseDrag = await tester.startGesture(
      tester.getCenter(aniEditableFinder),
      kind: PointerDeviceKind.mouse,
    );
    await mouseDrag.moveBy(const Offset(140, 0));
    await tester.pump();
    expect(aniScrollable.position.pixels, equals(0.0));
    await mouseDrag.up();
    await tester.pumpAndSettle();

    // Even an unguarded TextField under AppScrollBehavior resolves clamping physics.
    final fallbackEditableFinder = find.byType(EditableText).last;
    final fallbackScrollable = tester.state<ScrollableState>(
      find.descendant(
        of: fallbackEditableFinder,
        matching: find.byType(Scrollable),
      ),
    );
    expect(fallbackScrollable.position.physics, isA<ClampingScrollPhysics>());
  });

  testWidgets(
      'AnimeGridDelegate matches Discover desktop card width on default and scales compact/default/large consistently',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late ({int crossAxisCount, double cardWidth, double crossAxisSpacing, double mainAxisSpacing})
        compactLayout;
    late ({int crossAxisCount, double cardWidth, double crossAxisSpacing, double mainAxisSpacing})
        defaultLayout;
    late ({int crossAxisCount, double cardWidth, double crossAxisSpacing, double mainAxisSpacing})
        largeLayout;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(gridCardSize: 'default'),
        home: Builder(
          builder: (context) {
            compactLayout = AnimeGridDelegate.computeLayout(
              context: context,
              maxWidth: 1400,
              gridCardSize: 'compact',
            );
            defaultLayout = AnimeGridDelegate.computeLayout(
              context: context,
              maxWidth: 1400,
              gridCardSize: 'default',
            );
            largeLayout = AnimeGridDelegate.computeLayout(
              context: context,
              maxWidth: 1400,
              gridCardSize: 'large',
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(defaultLayout.cardWidth, closeTo(180.0, 12.0));
    expect(compactLayout.cardWidth, lessThan(defaultLayout.cardWidth));
    expect(largeLayout.cardWidth, greaterThan(defaultLayout.cardWidth));
    expect(compactLayout.crossAxisCount, greaterThan(defaultLayout.crossAxisCount));
    expect(largeLayout.crossAxisCount, lessThanOrEqualTo(defaultLayout.crossAxisCount));
  });

  testWidgets(
      'CommunityThreeColumnShell widens desktop timeline, avoids stretched empty sidebars, and renders single-row filter bar',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final searchCtrl = TextEditingController();
    addTearDown(searchCtrl.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          communityDiscoverSidebarProvider.overrideWith(
            (ref, postId) async => const CommunitySidebarModel(
              trendingAnime: [
                SidebarAnimeItemModel(
                  id: 1,
                  titleRomaji: 'Frieren',
                  titleEnglish: 'Frieren',
                  format: 'TV',
                  genres: ['Fantasy'],
                  avgScore: 9.3,
                  reason: 'For you',
                ),
              ],
              suggestedPosts: [
                FeedPostCardModel(
                  id: 10,
                  postType: 'social',
                  status: 'published',
                  title: 'Test Post',
                  excerpt: 'Short preview',
                  categoryTag: 'Discussion',
                  author: PostAuthorModel(id: 1, username: 'admin'),
                  createdAt: '2026-12-15T10:00:00Z',
                ),
              ],
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Scaffold(
            body: CommunityThreeColumnShell(
              centerChild: Column(
                children: [
                  CommunityFilterBar(
                    searchController: searchCtrl,
                    searchHint: 'Search...',
                    onSearchChanged: (_) {},
                    onSearchSubmitted: (_) {},
                    sortOptions: const [
                      CommunitySortOption(value: 'latest', label: 'Latest'),
                    ],
                    selectedSort: 'latest',
                    onSortSelected: (_) {},
                    tags: const ['All', 'Discussion'],
                    selectedTag: 'All',
                    onTagSelected: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final filterBarSize = tester.getSize(find.byType(CommunityFilterBar));
    expect(filterBarSize.width, greaterThan(640.0));
    // Single-row desktop toolbar stays compact (<< 90px) rather than stacking 2 rows.
    expect(filterBarSize.height, lessThan(70.0));
    // Right sidebar spans the full viewport height regardless of item count.
    final rightPanelSize = tester.getSize(
      find.byKey(const Key('community_right_suggested_posts_sidebar')),
    );
    expect(rightPanelSize.height, greaterThanOrEqualTo(800.0));
  });
}

class _LoadedSearchNotifier extends SearchNotifier {
  _LoadedSearchNotifier(Ref ref) : super(ref, Dio()) {
    state = const SearchSuccess(
      items: [
        AnimeModel(
          id: 1,
          titleRomaji: 'Frieren',
          titleEnglish: 'Frieren',
          format: 'TV',
          seasonYear: 2024,
          episodes: 28,
          avgScore: 9.3,
          genres: ['Adventure'],
        ),
        AnimeModel(
          id: 2,
          titleRomaji: 'Haikyu',
          titleEnglish: 'HAIKYU!! 3rd Season',
          format: 'TV',
          seasonYear: 2016,
          episodes: 10,
          avgScore: 8.7,
          genres: ['Comedy'],
        ),
        AnimeModel(
          id: 3,
          titleRomaji: 'Dandadan',
          titleEnglish: 'Dandadan',
          format: 'TV',
          seasonYear: 2024,
          episodes: 12,
          avgScore: 8.5,
          genres: ['Action'],
        ),
      ],
      query: 'Shounen',
      total: 3,
      filter: SearchFilter(),
    );
  }
}
