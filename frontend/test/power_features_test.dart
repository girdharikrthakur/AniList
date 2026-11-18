import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/anime_detail/widgets/binge_planner_card.dart';
import 'package:anitrack/features/anime_detail/widgets/franchise_timeline_graph.dart';
import 'package:anitrack/features/anime_detail/widgets/smart_episode_guide.dart';
import 'package:anitrack/features/anime_detail/widgets/theme_song_vault_card.dart';
import 'package:anitrack/features/profile/providers/taste_dna_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

void main() {
  late Directory tempHiveDir;

  setUpAll(() async {
    tempHiveDir = await Directory.systemTemp.createTemp('anitrack_test_');
    Hive.init(tempHiveDir.path);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
    await Hive.openBox(AppConstants.settingsBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempHiveDir.existsSync()) {
      tempHiveDir.deleteSync(recursive: true);
    }
  });

  const sampleAnime = AnimeDetailModel(
    id: 1535,
    anilistId: 1535,
    titleRomaji: 'DEATH NOTE',
    titleEnglish: 'Death Note',
    format: 'TV',
    episodes: 37,
    duration: 23,
    seasonYear: 2006,
    avgScore: 8.4,
    genres: ['Mystery', 'Psychological', 'Supernatural', 'Thriller'],
    relations: [
      AnimeRelationModel(
        relation: 'Sequel',
        title: 'Death Note Relight 2',
        type: 'SPECIAL',
        seasonYear: 2008,
      ),
      AnimeRelationModel(
        relation: 'Side Story',
        title: 'Death Note: Rewrite',
        type: 'SPECIAL',
        seasonYear: 2007,
      ),
    ],
    nextAiringEpisode: NextAiringEpisodeModel(
      episode: 12,
      airingAt: 1794500000,
      timeUntilAiring: 7200,
    ),
    themes: ThemeSongsModel(
      openings: ['1: "the WORLD" by Nightmare (eps 1-19)'],
      endings: ['1: "Alumina" by Nightmare (eps 1-19)'],
    ),
  );

  testWidgets('BingePlannerCard displays remaining episodes, countdown, and mode switch', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BingePlannerCard(
              anime: sampleAnime,
              currentProgress: 7,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Binge Planner & Schedule'), findsOneWidget);
    expect(find.textContaining('30 episodes left'), findsOneWidget);
    expect(find.textContaining('Episode 12 drops in'), findsOneWidget);
    expect(find.text('Daily Pace: 2 episodes/day'), findsOneWidget);
    expect(find.text('15 days'), findsOneWidget);

    await tester.tap(find.text('Target Date'));
    await tester.pumpAndSettle();
    expect(find.text('Pace Mode'), findsOneWidget);
    expect(find.text('REQUIRED PACE'), findsOneWidget);
  });

  testWidgets('FranchiseTimelineGraph renders Story, Release, and Canon modes cleanly', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FranchiseTimelineGraph(anime: sampleAnime),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Franchise Watch Order (2)'), findsOneWidget);
    expect(find.text('Death Note'), findsOneWidget);
    expect(find.text('Death Note Relight 2'), findsOneWidget);
    expect(find.text('Death Note: Rewrite'), findsOneWidget);

    await tester.tap(find.text('Canon Only'));
    await tester.pumpAndSettle();
    expect(find.text('Death Note Relight 2'), findsOneWidget);
    expect(find.text('Death Note: Rewrite'), findsNothing);
  });

  testWidgets('ThemeSongVaultCard parses OP/ED titles and switches tabs', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ThemeSongVaultCard(
                animeTitle: 'Death Note',
                themes: sampleAnime.themes,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Theme Song Vault'), findsOneWidget);
    expect(find.text('the WORLD'), findsOneWidget);
    expect(find.textContaining('Nightmare'), findsOneWidget);

    await tester.tap(find.text('Endings (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Alumina'), findsOneWidget);
  });

  test('TasteDnaProfile computes compatibility match score within valid bounds', () {
    const profile = TasteDnaProfile(
      axes: [
        TasteAxisScore(label: 'Psychological', value: 0.95),
        TasteAxisScore(label: 'Adrenaline', value: 0.35),
        TasteAxisScore(label: 'Emotion', value: 0.45),
        TasteAxisScore(label: 'Worldbuilding', value: 0.60),
        TasteAxisScore(label: 'Wholesome', value: 0.20),
        TasteAxisScore(label: 'Classics', value: 0.80),
      ],
      archetypeTitle: 'Mind-Game Strategist',
      archetypeDescription: 'Prefers mind-games.',
      analyzedEntries: 12,
      topGenres: ['Psychological', 'Mystery'],
    );

    const psychAnime = AnimeModel(
      id: 1,
      titleRomaji: 'Monster',
      seasonYear: 2004,
      avgScore: 8.9,
      genres: ['Mystery', 'Psychological', 'Thriller'],
    );

    final match = profile.computeMatch(psychAnime);
    expect(match.scorePercent, greaterThanOrEqualTo(80));
    expect(match.scorePercent, lessThanOrEqualTo(99));
    expect(match.reason, contains('Psychological'));
  });

  test('StreamingLinkModel.isWatchPlatform excludes social media and official sites', () {
    const netflix = StreamingLinkModel(
      id: 1,
      site: 'Netflix',
      url: 'https://www.netflix.com/title/123',
      type: 'STREAMING',
    );
    const crunchy = StreamingLinkModel(
      id: 2,
      site: 'Crunchyroll',
      url: 'https://www.crunchyroll.com/series/abc',
      type: 'streaming',
    );
    const twitter = StreamingLinkModel(
      id: 3,
      site: 'Twitter',
      url: 'https://twitter.com/anime_official',
      type: 'SOCIAL',
    );
    const instagram = StreamingLinkModel(
      id: 4,
      site: 'Instagram',
      url: 'https://instagram.com/anime_official',
      type: 'SOCIAL',
    );
    const officialSite = StreamingLinkModel(
      id: 5,
      site: 'Official Site',
      url: 'https://fruba.jp',
      type: 'streaming',
    );

    expect(netflix.isWatchPlatform, isTrue);
    expect(crunchy.isWatchPlatform, isTrue);
    expect(twitter.isWatchPlatform, isFalse);
    expect(instagram.isWatchPlatform, isFalse);
    expect(officialSite.isWatchPlatform, isFalse);
  });

  testWidgets('SmartEpisodeGuide hides redundant Manga Canon chip when 0 fillers exist',
      (tester) async {
    const canonAnime = AnimeDetailModel(
      id: 901,
      titleRomaji: 'Fruits Basket: 2nd Season',
      episodesList: [
        EpisodeItemModel(
          id: 1,
          number: 1,
          title: 'Hello Again',
          thumbnailUrl: 'https://example.com/ep1.jpg',
        ),
        EpisodeItemModel(
          id: 2,
          number: 2,
          title: 'Eat Somen With Your Friends',
          thumbnailUrl: 'https://example.com/ep2.jpg',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          animeEpisodesProvider(901).overrideWith((ref) async => canonAnime.episodesList),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SmartEpisodeGuide(anime: canonAnime),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All (2)'), findsOneWidget);
    expect(find.text('All Canon (No Fillers)'), findsOneWidget);
    expect(find.textContaining('Manga Canon ('), findsNothing);
    expect(find.text('Hello Again'), findsOneWidget);
  });
}
