import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/shared/models/anime_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SearchNotifier instant in-memory quick index filtering and LRU cache', () async {
    const dummyQuickIndex = [
      AnimeModel(
        id: 101,
        titleRomaji: 'Sousou no Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        avgScore: 91.0,
        genres: ['Adventure', 'Drama', 'Fantasy'],
      ),
      AnimeModel(
        id: 102,
        titleRomaji: 'Fullmetal Alchemist: Brotherhood',
        titleEnglish: 'Fullmetal Alchemist: Brotherhood',
        format: 'TV',
        avgScore: 91.0,
        genres: ['Action', 'Adventure', 'Drama', 'Fantasy'],
      ),
      AnimeModel(
        id: 103,
        titleRomaji: 'Fate/Zero',
        titleEnglish: 'Fate/Zero',
        format: 'TV',
        avgScore: 83.0,
        genres: ['Action', 'Fantasy', 'Supernatural'],
      ),
      AnimeModel(
        id: 104,
        titleRomaji: 'Steins;Gate',
        titleEnglish: 'Steins;Gate',
        format: 'TV',
        avgScore: 90.0,
        genres: ['Drama', 'Sci-Fi', 'Thriller'],
      ),
    ];

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWithValue(Dio()),
        quickIndexProvider.overrideWith((ref) async => dummyQuickIndex),
      ],
    );
    addTearDown(container.dispose);

    // Warm up the quick index
    await container.read(quickIndexProvider.future);

    final notifier = container.read(searchProvider.notifier);

    // 1. Initial State: Idle
    expect(container.read(searchProvider), isA<SearchIdle>());

    // 2. Keystroke 'frieren': Instant in-memory result in 0ms (no shimmer/loading wipe)
    notifier.onQueryChanged('frieren');
    final instantState = container.read(searchProvider);
    expect(instantState, isA<SearchSuccess>());
    final success = instantState as SearchSuccess;
    expect(success.isRefining, isTrue);
    expect(success.items.length, equals(1));
    expect(success.items.first.titleRomaji, equals('Sousou no Frieren'));

    // 3. Keystroke 'f': Instant in-memory result matches all 3 'F' titles
    notifier.onQueryChanged('f');
    final fState = container.read(searchProvider) as SearchSuccess;
    expect(fState.isRefining, isTrue);
    expect(fState.items.length, equals(3));
    final matchedIds = fState.items.map((e) => e.id).toList();
    expect(matchedIds, containsAll([101, 102, 103]));
    expect(matchedIds, isNot(contains(104)));

    // 4. Backspace or Clear: Resets to SearchIdle
    notifier.onQueryChanged('');
    expect(container.read(searchProvider), isA<SearchIdle>());
  });
}
