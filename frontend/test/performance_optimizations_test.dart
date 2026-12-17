import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/widgets/desktop_sidebar_profile_card.dart';
import 'package:anitrack/features/anime_detail/models/voice_actor_model.dart';
import 'package:anitrack/features/anime_detail/providers/voice_actor_provider.dart';
import 'package:anitrack/features/anime_detail/screens/voice_actor_detail_screen.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/upcoming/models/upcoming_bundle_model.dart';
import 'package:anitrack/features/upcoming/providers/upcoming_provider.dart';
import 'package:anitrack/features/upcoming/screens/upcoming_anime_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

void main() {
  test('DiscoverBundleData parses bundled cold-start sections cleanly', () {
    final bundle = DiscoverBundleData.fromJson({
      'featured': [
        {
          'id': 1,
          'title': 'Frieren',
          'category': 'TRENDING',
          'badge_label': 'TOP',
        },
      ],
      'trending': [
        {'id': 10, 'title_romaji': 'Frieren'},
      ],
      'seasonal': [],
      'action': [
        {'id': 11, 'title_romaji': 'Attack on Titan'},
      ],
      'romance': [],
      'slice_of_life': [],
      'psychological': [],
      'sci_fi': [],
      'top_rated': [
        {'id': 12, 'title_romaji': 'Fullmetal Alchemist'},
      ],
    });

    expect(bundle.featured.length, 1);
    expect(bundle.featured.first.title, 'Frieren');
    expect(bundle.trending.single.titleRomaji, 'Frieren');
    expect(bundle.action.single.titleRomaji, 'Attack on Titan');
    expect(bundle.topRated.single.titleRomaji, 'Fullmetal Alchemist');
  });

  testWidgets('GlassContainer and GlassCard skip BackdropFilter when blur is disabled',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              GlassContainer(
                enableBlur: false,
                child: Text('NoBlurContainer'),
              ),
              GlassCard(
                child: Text('DefaultCard'),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('NoBlurContainer'), findsOneWidget);
    expect(find.text('DefaultCard'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('AniNetworkImage clamps auto-derived memCacheWidth at 2x DPR and 1440px max',
      (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(devicePixelRatio: 3.5),
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                AniNetworkImage(
                  imageUrl: 'https://cdn.example.com/a.jpg',
                  width: 160,
                  height: 240,
                ),
                AniNetworkImage(
                  imageUrl: 'https://cdn.example.com/b.jpg',
                  width: 1000,
                  height: 300,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final images = tester
        .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
        .toList();
    expect(images[0].memCacheWidth, 320); // 160 * 2.0 (clamped from 3.5)
    expect(images[1].memCacheWidth, 1440); // 1000 * 2.0 capped at 1440
  });

  testWidgets('AniShellBranchTransition uses compositor FadeTransition without Opacity saveLayer',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AniShellBranchTransition(
            activeIndex: 0,
            child: Text('Tab Content'),
          ),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(AniShellBranchTransition),
        matching: find.byType(FadeTransition),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AniShellBranchTransition),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
  });

  test('decodeDioJsonAdaptive handles small sync and large off-thread JSON payloads', () async {
    final smallResult = await decodeDioJsonAdaptive('{"ok":true,"count":3}');
    expect(smallResult, equals({'ok': true, 'count': 3}));

    final largeItems = List.generate(
      900,
      (i) => {'id': i, 'title': 'Anime Title Entry Number $i'},
    );
    final largeRaw = jsonEncode({'items': largeItems});
    expect(largeRaw.length, greaterThanOrEqualTo(dioBackgroundDecodeThresholdChars));

    final largeResult = await decodeDioJsonAdaptive(largeRaw);
    expect(largeResult, isA<Map<String, dynamic>>());
    expect((largeResult['items'] as List).length, 900);
  });

  testWidgets('VoiceActorDetailScreen uses lazy SliverGrid instead of eager shrinkWrap GridView',
      (tester) async {
    final roles = List.generate(
      120,
      (i) => VoiceActorRoleItemModel(
        animeId: i + 1,
        animeTitle: 'Role Anime $i',
        characterName: 'Character $i',
      ),
    );
    final va = VoiceActorDetailModel(
      id: 99,
      nameFull: 'Test Seiyuu',
      roles: roles,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceActorDetailProvider('99').overrideWith((ref) async => va),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const VoiceActorDetailScreen(identifier: '99'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
    expect(find.text('Role Anime 0'), findsOneWidget);
    expect(find.text('Role Anime 119'), findsNothing);
  });

  testWidgets('UpcomingAnimeScreen grid mode uses lazy SliverGrid instead of eager shrinkWrap GridView',
      (tester) async {
    final items = List.generate(
      90,
      (i) => AnimeModel(
        id: i + 1,
        titleRomaji: 'Upcoming Title $i',
        titleEnglish: 'Upcoming Title $i',
        status: 'NOT_YET_RELEASED',
        format: 'TV',
        season: 'FALL',
        seasonYear: 2027,
        popularity: 5000 - i,
      ),
    );
    final bundle = UpcomingBundleModel(
      totalUpcoming: items.length,
      heroSlides: const [],
      rails: [
        UpcomingRailModel(
          id: 'scheduled_premieres',
          title: 'Confirmed Premieres',
          subtitle: 'Scheduled',
          icon: 'calendar_month',
          items: items,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          upcomingBundleProvider.overrideWith((ref) async => bundle),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: AppTheme.darkTheme(),
          home: Consumer(
            builder: (context, ref, _) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ref.read(selectedUpcomingFilterProvider) != 'Scheduled') {
                  ref.read(selectedUpcomingFilterProvider.notifier).state = 'Scheduled';
                }
              });
              return const UpcomingAnimeScreen();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SliverGrid), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
    expect(find.text('Upcoming Title 0'), findsOneWidget);
    expect(find.text('Upcoming Title 89'), findsNothing);
  });

  testWidgets('AnimatedProfileAvatar and DesktopSidebarProfileCard wrap animated painters in RepaintBoundary',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                width: 180,
                child: DesktopSidebarProfileCard(isCollapsed: false),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.ancestor(
        of: find.byType(CustomPaint),
        matching: find.byType(RepaintBoundary),
      ),
      findsWidgets,
    );
  });
}
