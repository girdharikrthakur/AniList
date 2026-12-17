import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/router/app_router.dart';
import 'package:anitrack/shared/models/anime_model.dart';

void main() {
  const sampleAnime = AnimeModel(
    id: 79,
    anilistId: 182205,
    malId: 59970,
    titleRomaji: 'Tensei Shitara Slime Datta Ken 4th Season',
    titleEnglish: 'That Time I Got Reincarnated as a Slime Season 4',
    genres: ['Action', 'Fantasy'],
  );

  group('Router GoRouterState.extra deserialization guards', () {
    test('parseAnimeDetailExtra handles AnimeModel directly', () {
      final parsed = parseAnimeDetailExtra(sampleAnime);
      expect(parsed.initialAnime?.id, 79);
      expect(parsed.heroTag, isNull);
    });

    test('parseAnimeDetailExtra handles typed wrapped map', () {
      final parsed = parseAnimeDetailExtra({
        'anime': sampleAnime,
        'heroTag': 'discover_79',
      });
      expect(parsed.initialAnime?.id, 79);
      expect(parsed.heroTag, 'discover_79');
    });

    test('parseAnimeDetailExtra rehydrates JSON-decoded wrapped anime map', () {
      final jsonExtra = <String, dynamic>{
        'anime': sampleAnime.toJson(),
        'heroTag': 'discover_79',
      };

      final parsed = parseAnimeDetailExtra(jsonExtra);
      expect(parsed.initialAnime, isNotNull);
      expect(parsed.initialAnime!.id, 79);
      expect(
        parsed.initialAnime!.titleEnglish,
        'That Time I Got Reincarnated as a Slime Season 4',
      );
      expect(parsed.heroTag, 'discover_79');
    });

    test('parseAnimeDetailExtra rehydrates direct JSON-decoded AnimeModel map', () {
      final parsed = parseAnimeDetailExtra(sampleAnime.toJson());
      expect(parsed.initialAnime, isNotNull);
      expect(parsed.initialAnime!.id, 79);
      expect(parsed.heroTag, isNull);
    });

    test('parseAnimeDetailExtra tolerates dynamic maps and malformed payloads', () {
      final dynamicMap = <dynamic, dynamic>{
        'anime': <dynamic, dynamic>{'unexpected': true},
        'heroTag': 42,
      };
      final malformed = parseAnimeDetailExtra(dynamicMap);
      expect(malformed.initialAnime, isNull);
      expect(malformed.heroTag, isNull);

      final primitive = parseAnimeDetailExtra('invalid');
      expect(primitive.initialAnime, isNull);
      expect(primitive.heroTag, isNull);
    });

    test('parseExtraMap, parseExtraString, and parseExtraInt guard mismatched types', () {
      final map = parseExtraMap(<dynamic, dynamic>{
        'postType': 'news',
        'title': 123,
        'linkedAnimeId': '79',
        'otherNum': 42.0,
        'badNum': true,
      });

      expect(parseExtraString(map, 'postType'), 'news');
      expect(parseExtraString(map, 'title'), isNull);
      expect(parseExtraInt(map, 'linkedAnimeId'), 79);
      expect(parseExtraInt(map, 'otherNum'), 42);
      expect(parseExtraInt(map, 'badNum'), isNull);
      expect(parseExtraMap('not-a-map'), isNull);
    });
  });
}
