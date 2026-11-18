import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';

void main() {
  group('Metadata self-healing checks', () {
    test('AnimeDetailModel.needsMetadataHeal detects incomplete or dead-cover entries', () {
      const complete = AnimeDetailModel(
        id: 1,
        titleRomaji: 'Complete Anime',
        description: 'Full description present.',
        coverImageLarge: 'https://cdn.example.com/cover.jpg',
        genres: ['Action'],
        studios: [StudioModel(id: 10, name: 'Bones', isMain: true)],
        characters: [CharacterModel(id: 1, nameFull: 'Protagonist', role: 'MAIN')],
      );
      expect(complete.needsMetadataHeal, isFalse);

      const missingDesc = AnimeDetailModel(
        id: 2,
        titleRomaji: 'No Desc',
        description: '',
        coverImageLarge: 'https://cdn.example.com/cover.jpg',
        genres: ['Action'],
        studios: [StudioModel(id: 10, name: 'Bones', isMain: true)],
        characters: [CharacterModel(id: 1, nameFull: 'Protagonist', role: 'MAIN')],
      );
      expect(missingDesc.needsMetadataHeal, isTrue);

      const deadCover = AnimeDetailModel(
        id: 3,
        titleRomaji: 'Dead Hash',
        description: 'Has description.',
        coverImageLarge: 'https://s4.anilist.co/file/anilistcdn/media/anime/cover/large/bx1535-lawMgsuXDxIC.jpg',
        genres: ['Mystery'],
        studios: [StudioModel(id: 11, name: 'Madhouse', isMain: true)],
        characters: [CharacterModel(id: 1, nameFull: 'Light', role: 'MAIN')],
      );
      expect(deadCover.needsMetadataHeal, isTrue);

      const missingStudios = AnimeDetailModel(
        id: 4,
        titleRomaji: 'Missing Studios',
        description: 'Has description.',
        coverImageLarge: 'https://cdn.example.com/cover.jpg',
        genres: ['Drama'],
        studios: [],
        characters: [CharacterModel(id: 1, nameFull: 'Lead', role: 'MAIN')],
      );
      expect(missingStudios.needsMetadataHeal, isTrue);

      const customIncomplete = AnimeDetailModel(
        id: 5,
        titleRomaji: 'Custom Series',
        source: 'custom',
        isCustom: true,
        description: null,
        coverImageLarge: null,
        genres: [],
        studios: [],
        characters: [],
      );
      expect(customIncomplete.needsMetadataHeal, isFalse);
    });

    test('AnimeDetailModel.fromJson parses is_custom and fetched_at safely', () {
      final model = AnimeDetailModel.fromJson({
        'id': 9,
        'title_romaji': 'Custom Item',
        'source': 'custom',
        'is_custom': true,
        'fetched_at': '2026-11-12T10:00:00Z',
      });
      expect(model.isCustom, isTrue);
      expect(model.fetchedAt, isNotNull);
      expect(model.needsMetadataHeal, isFalse);
    });

    test('episodesNeedEnrichment detects empty lists, partial placeholders, and missing stills', () {
      expect(episodesNeedEnrichment(const []), isTrue);

      const partialPlaceholder = [
        EpisodeItemModel(id: 1, number: 1, title: 'Episode 1', thumbnailUrl: null),
        EpisodeItemModel(
          id: 2,
          number: 2,
          title: 'Real Episode Title',
          thumbnailUrl: 'https://cdn.example.com/ep2.jpg',
        ),
      ];
      expect(episodesNeedEnrichment(partialPlaceholder), isTrue);

      const allMissingThumbs = [
        EpisodeItemModel(id: 3, number: 1, title: 'Dawn', thumbnailUrl: null),
        EpisodeItemModel(id: 4, number: 2, title: 'Dusk', thumbnailUrl: null),
      ];
      expect(episodesNeedEnrichment(allMissingThumbs), isTrue);

      const completeEpisodes = [
        EpisodeItemModel(
          id: 5,
          number: 1,
          title: 'Dawn',
          thumbnailUrl: 'https://cdn.example.com/ep1.jpg',
        ),
        EpisodeItemModel(
          id: 6,
          number: 2,
          title: 'Dusk',
          thumbnailUrl: 'https://cdn.example.com/ep2.jpg',
        ),
      ];
      expect(episodesNeedEnrichment(completeEpisodes), isFalse);
    });
  });
}
