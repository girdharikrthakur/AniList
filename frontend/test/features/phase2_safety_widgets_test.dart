import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/analytics_service.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/widgets/feed_post_card.dart';
import 'package:anitrack/features/community/widgets/rich_block_renderer.dart';
import 'package:anitrack/features/community/widgets/spoiler_media_shield.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class _StubFlagsNotifier extends FeatureFlagsNotifier {
  _StubFlagsNotifier() : super(Dio()) {
    state = const FeatureFlagsState();
  }

  @override
  Future<void> loadFlags({bool force = false}) async {}
}

class _StubAuthNotifier extends AuthStateNotifier {
  _StubAuthNotifier(Ref ref)
      : super(
          ref.read(dioProvider),
          ref.read(tokenStorageProvider),
          ref.read(dataCacheServiceProvider),
        ) {
    state = const Unauthenticated();
  }

  @override
  Future<void> checkAuthStatus() async {}
}

class _CapturingSearchAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{"query":"Anime","items":['
      '{"id":10,"title_romaji":"Safe Anime","genres":["Action"],"is_adult":false},'
      '{"id":11,"title_romaji":"Adult Flagged Anime","genres":["Action"],"is_adult":true},'
      '{"id":12,"title_romaji":"Hentai Genre Anime","genres":["Hentai"],"is_adult":false}'
      '],"total":3,"page":1,"per_page":25,"total_pages":1,"has_next":false}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempHiveDir;

  setUpAll(() async {
    tempHiveDir = await Directory.systemTemp.createTemp('anitrack_ph2_safety_');
    Hive.init(tempHiveDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.communityBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempHiveDir.exists()) {
      await tempHiveDir.delete(recursive: true);
    }
  });

  testWidgets('SpoilerMediaShield protects cover, video, and youtube until revealed', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SpoilerMediaShield(
            enabled: true,
            label: 'Final Episode Twist',
            child: SizedBox(
              width: 300,
              height: 180,
              child: Text('SPOILER_MEDIA_CONTENT'),
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('spoiler_media_veil')), findsOneWidget);
    expect(find.text('Final Episode Twist'), findsOneWidget);
    expect(find.byKey(const Key('spoiler_media_reveal_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('spoiler_media_reveal_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('spoiler_media_veil')), findsNothing);
    expect(find.text('SPOILER_MEDIA_CONTENT'), findsOneWidget);
  });

  testWidgets('FeedPostCard cover and YouTube block render spoiler veil when enabled', (tester) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final coverPost = FeedPostCardModel(
      id: 101,
      postType: 'news',
      status: 'published',
      title: 'Spoiler Cover Post',
      excerpt: 'Excerpt text',
      categoryTag: 'News',
      coverImageUrl: 'https://example.com/spoiler-cover.jpg',
      style: const PostStyleModel(spoilerShield: true, spoilerLabel: 'Cover Spoiler'),
      author: const PostAuthorModel(id: 1, username: 'tester'),
      createdAt: now,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          featureFlagsProvider.overrideWith((ref) => _StubFlagsNotifier()),
          authStateProvider.overrideWith((ref) => _StubAuthNotifier(ref)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  FeedPostCard(post: coverPost),
                  const SizedBox(height: 16),
                  const RichBlockRenderer(
                    blocks: [
                      ContentBlockModel(
                        id: 'yt1',
                        type: 'youtube',
                        url: 'https://youtu.be/dQw4w9WgXcQ',
                        videoId: 'dQw4w9WgXcQ',
                      ),
                    ],
                    style: PostStyleModel(
                      spoilerShield: true,
                      spoilerLabel: 'Trailer Spoiler',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('spoiler_media_veil')), findsNWidgets(2));
    expect(find.text('Cover Spoiler'), findsOneWidget);
    expect(find.text('Trailer Spoiler'), findsOneWidget);
  });

  test('SearchNotifier filters 18+ results and passes filter_18_plus=true by default', () async {
    final adapter = _CapturingSearchAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000/api/v1'))
      ..httpClientAdapter = adapter;

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(dio),
        analyticsServiceProvider.overrideWithValue(AnalyticsService(dio: dio)),
        quickIndexProvider.overrideWith((ref) async => [
              const AnimeModel(id: 10, titleRomaji: 'Safe Anime', genres: ['Action']),
              const AnimeModel(id: 11, titleRomaji: 'Adult Flagged Anime', isAdult: true),
            ]),
      ],
    );
    addTearDown(container.dispose);

    // Default preference has filter18Plus == true
    expect(container.read(userPreferencesProvider).filter18Plus, isTrue);

    await container.read(searchProvider.notifier).submitSearch('Anime');

    expect(adapter.requests, isNotEmpty);
    expect(adapter.requests.first.queryParameters['filter_18_plus'], isTrue);

    final state = container.read(searchProvider);
    expect(state, isA<SearchSuccess>());
    final items = (state as SearchSuccess).items;
    expect(items.map((a) => a.id).toList(), [10]);
  });
}
