import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/anime_detail/models/anime_compare_model.dart';
import 'package:anitrack/features/anime_detail/models/journey_receipt_model.dart';
import 'package:anitrack/features/anime_detail/models/seiyuu_constellation_model.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/features/community/models/watch_party_model.dart';
import 'package:anitrack/features/scrobble/models/scrobble_models.dart';
import 'package:anitrack/shared/models/anime_model.dart';

void main() {
  group('FIX-09 resolveMediaUrl across all Flutter domain models', () {
    test('resolveMediaUrl expands relative /media and /uploads paths to API origin', () {
      expect(resolveMediaUrl('/media/cached/covers/1_large.jpg'), 'http://127.0.0.1:8000/media/cached/covers/1_large.jpg');
      expect(resolveMediaUrl('media/cached/banners/1.jpg'), 'http://127.0.0.1:8000/media/cached/banners/1.jpg');
      expect(resolveMediaUrl('/uploads/avatars/u1.png'), 'http://127.0.0.1:8000/uploads/avatars/u1.png');
      expect(resolveMediaUrl('https://cdn.example.com/a.jpg'), 'https://cdn.example.com/a.jpg');
    });

    test('AnimeComparisonItemModel, AnimeJourneyReceiptModel, SeiyuuConstellation normalize URLs', () {
      final comp = AnimeComparisonItemModel.fromJson({
        'id': 1,
        'title': 'Show A',
        'cover_image': '/media/cached/covers/1_large.jpg',
        'banner_image': 'media/cached/banners/1.jpg',
        'total_hours': 8.0,
      });
      expect(comp.coverImage, 'http://127.0.0.1:8000/media/cached/covers/1_large.jpg');
      expect(comp.bannerImage, 'http://127.0.0.1:8000/media/cached/banners/1.jpg');

      final receipt = AnimeJourneyReceiptModel.fromJson({
        'anime_id': 1,
        'anime_title': 'Show A',
        'cover_image': '/media/cached/covers/1_large.jpg',
        'user_handle': 'otaku',
        'episodes_watched': 12,
        'total_hours_spent': 4.8,
        'notes_count': 2,
        'receipt_code': 'RC-1',
      });
      expect(receipt.coverImage, 'http://127.0.0.1:8000/media/cached/covers/1_large.jpg');

      final seiyuu = SeiyuuConstellationResponseModel.fromJson({
        'anime_id': 1,
        'anime_title': 'Show A',
        'constellation': [
          {
            'voice_actor_name': 'Kenjiro Tsuda',
            'voice_actor_image': '/media/cached/voice_actors/10.jpg',
            'current_character_name': 'Nanami',
            'iconic_roles': [
              {
                'character_name': 'Kaiba',
                'character_image': 'media/cached/characters/20.jpg',
                'anime_id': 2,
                'anime_title': 'DM',
                'anime_cover': '/media/cached/covers/2_large.jpg',
              },
            ],
          },
        ],
      });
      expect(seiyuu.constellation.single.voiceActorImage, 'http://127.0.0.1:8000/media/cached/voice_actors/10.jpg');
      expect(seiyuu.constellation.single.iconicRoles.single.characterImage, 'http://127.0.0.1:8000/media/cached/characters/20.jpg');
      expect(seiyuu.constellation.single.iconicRoles.single.animeCover, 'http://127.0.0.1:8000/media/cached/covers/2_large.jpg');
    });

    test('UserModel, CommunityModels, WatchParty, Scrobble & AdminModels normalize URLs', () {
      final user = UserModel.fromJson({
        'id': 5,
        'email': 'u@example.com',
        'username': 'u',
        'avatar_url': '/uploads/avatars/5.jpg',
      });
      expect(user.avatarUrl, 'http://127.0.0.1:8000/uploads/avatars/5.jpg');

      final block = ContentBlockModel.fromJson({
        'id': 'b1',
        'type': 'anime_embed',
        'anime_id': 9,
        'anime_cover': '/media/cached/covers/9_large.jpg',
      });
      expect(block.animeCover, 'http://127.0.0.1:8000/media/cached/covers/9_large.jpg');

      final author = PostAuthorModel.fromJson({
        'id': 3,
        'username': 'a',
        'avatar_url': '/media/cached/avatars/3.jpg',
      });
      expect(author.avatarUrl, 'http://127.0.0.1:8000/media/cached/avatars/3.jpg');

      final linked = LinkedAnimeSnippetModel.fromJson({
        'id': 4,
        'title_romaji': 'Test',
        'cover_image_large': '/media/cached/covers/4_large.jpg',
      });
      expect(linked.coverImageLarge, 'http://127.0.0.1:8000/media/cached/covers/4_large.jpg');

      final chat = WatchPartyChatMessageModel.fromJson({
        'id': 'm1',
        'user_handle': 'h',
        'user_avatar': '/uploads/avatars/h.png',
        'timestamp_seconds': 10,
        'message': 'hi',
      });
      expect(chat.userAvatar, 'http://127.0.0.1:8000/uploads/avatars/h.png');

      final scrobble = ScrobbleEventItem.fromJson({
        'id': 1,
        'user_id': 5,
        'provider': 'crunchyroll',
        'raw_title': 'Show',
        'parsed_episode': 1,
        'progress_percent': 90,
        'watched_seconds': 1200,
        'status': 'applied',
        'anime_cover_image': '/media/cached/covers/8_large.jpg',
        'created_at': '2026-01-01T00:00:00Z',
        'candidates': [
          {
            'anime_id': 8,
            'title_romaji': 'Show',
            'cover_image': 'media/cached/covers/8_medium.jpg',
          }
        ],
      });
      expect(scrobble.animeCoverImage, 'http://127.0.0.1:8000/media/cached/covers/8_large.jpg');
      expect(scrobble.candidates.single.coverImage, 'http://127.0.0.1:8000/media/cached/covers/8_medium.jpg');
    });
  });
}
