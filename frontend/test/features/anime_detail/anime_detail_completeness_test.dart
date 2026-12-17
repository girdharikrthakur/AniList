import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/anime_detail/screens/anime_detail_screen.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return Future<ResponseBody>.error(
      DioException.connectionError(requestOptions: options, reason: 'Offline test'),
    );
  }

  @override
  void close({bool force = false}) {}
}

class _TestPrefsNotifier extends UserPreferencesNotifier {
  _TestPrefsNotifier(super.ref, UserPreferences initial) {
    state = initial;
  }
}

class _TestSubsNotifier extends AnimeNotificationSubsNotifier {
  _TestSubsNotifier(super.ref);

  @override
  Future<void> syncFromServer({bool force = false}) async {}
}

class _TestFlagsNotifier extends FeatureFlagsNotifier {
  _TestFlagsNotifier(super.dio) {
    state = const FeatureFlagsState();
  }
}

void main() {
  group('FIX-08 AnimeDetailModel & AnimeDetailScreen completeness', () {
    test('AnimeDetailModel.fromJson preserves availableEpisodes, originalSource, synonyms, staff & galleryImages', () {
      final model = AnimeDetailModel.fromJson({
        'id': 42,
        'title_romaji': 'Sousou no Frieren',
        'title_english': 'Frieren: Beyond Journey\'s End',
        'episodes': 28,
        'available_episodes': 14,
        'source': 'anilist',
        'data_source': 'local_db',
        'is_cache_hit': true,
        'original_source': 'MANGA',
        'country_of_origin': 'JP',
        'trending': 98,
        'broadcast_day': 'Friday',
        'broadcast_time': '23:00',
        'trailer_site': 'youtube',
        'trailer_thumbnail': '/media/cached/trailers/42.jpg',
        'synonyms': ['Frieren at the Funeral', '葬送のフリーレン'],
        'staff': [
          {
            'id': 701,
            'name': 'Keiichiro Saito',
            'role': 'Director',
            'image': '/media/cached/staff/701.jpg',
          }
        ],
        'gallery_images': [
          {
            'id': 1,
            'image_url': '/media/cached/stills/42_1.jpg',
            'image_type': 'screenshot',
            'source': 'kitsu',
            'caption': 'Episode 1 Sunset',
            'is_custom': true,
          }
        ],
      });

      expect(model.availableEpisodes, 14);
      expect(model.originalSource, 'MANGA');
      expect(model.countryOfOrigin, 'JP');
      expect(model.trending, 98);
      expect(model.broadcastDay, 'Friday');
      expect(model.broadcastTime, '23:00');
      expect(model.trailerSite, 'youtube');
      expect(model.trailerThumbnail, 'http://127.0.0.1:8000/media/cached/trailers/42.jpg');
      expect(model.synonyms, ['Frieren at the Funeral', '葬送のフリーレン']);
      expect(model.staff.single.name, 'Keiichiro Saito');
      expect(model.staff.single.role, 'Director');
      expect(model.staff.single.imageUrl, 'http://127.0.0.1:8000/media/cached/staff/701.jpg');
      expect(model.galleryImages.single.imageType, 'screenshot');
      expect(model.galleryImages.single.caption, 'Episode 1 Sunset');
      expect(model.galleryImages.single.isCustom, isTrue);
      expect(model.galleryImages.single.imageUrl, 'http://127.0.0.1:8000/media/cached/stills/42_1.jpg');
    });

    testWidgets('AnimeDetailScreen displays originalSource, alt titles, staff, broadcast & attribution footer', (tester) async {
      final detail = AnimeDetailModel(
        id: 77,
        anilistId: 154587,
        malId: 52991,
        titleRomaji: 'Frieren',
        titleEnglish: 'Frieren',
        status: 'RELEASING',
        format: 'TV',
        episodes: 28,
        availableEpisodes: 10,
        duration: 24,
        source: 'anilist',
        dataSource: 'local_db',
        originalSource: 'LIGHT_NOVEL',
        countryOfOrigin: 'JP',
        broadcastDay: 'Friday',
        broadcastTime: '23:00',
        trailerUrl: 'https://www.youtube.com/watch?v=ZEkwCGJ3o7M',
        trailerSite: 'youtube',
        trailerThumbnail: 'http://127.0.0.1:8000/media/cached/trailers/77.jpg',
        fetchedAt: DateTime.utc(2026, 11, 20),
        synonyms: const ['Sousou Alternative'],
        staff: const [
          AnimeStaffMemberModel(name: 'Evan Call', role: 'Music'),
        ],
      );

      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioProvider.overrideWithValue(Dio()..httpClientAdapter = _OfflineAdapter()),
            animeDetailProvider(77).overrideWith((ref) async => detail),
            currentUserProvider.overrideWithValue(null),
            isAuthenticatedProvider.overrideWithValue(false),
            animeNotificationSubsProvider.overrideWith((ref) => _TestSubsNotifier(ref)),
            featureFlagsProvider.overrideWith((ref) => _TestFlagsNotifier(ref.watch(dioProvider))),
            userPreferencesProvider.overrideWith((ref) => _TestPrefsNotifier(ref, const UserPreferences())),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AnimeDetailScreen(animeId: 77),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('LIGHT NOVEL'), findsOneWidget);
      expect(find.text('Sousou Alternative'), findsOneWidget);
      expect(find.text('Evan Call'), findsOneWidget);
      expect(find.text('Friday 23:00'), findsOneWidget);

      // Verify compact 4-column desktop key specs grid fits cleanly in compact height
      final specsGrid = find.byKey(const ValueKey('detail_key_specs_grid'));
      expect(specsGrid, findsOneWidget);
      expect(tester.getSize(specsGrid).height, lessThan(110.0));
      expect(
        tester.getTopLeft(find.text('LIGHT NOVEL')).dy,
        equals(tester.getTopLeft(find.text('24 mins')).dy),
      );
      expect(
        tester.getTopLeft(find.text('JP')).dy,
        greaterThan(tester.getTopLeft(find.text('LIGHT NOVEL')).dy),
      );
      expect(find.textContaining('Last Updated:'), findsNothing);
      expect(find.textContaining('Catalog Source:'), findsNothing);
      expect(find.text('AniList #154587'), findsNothing);
      expect(find.text('MAL #52991'), findsNothing);
      expect(find.text('Watch Trailer'), findsOneWidget);
      expect(find.text('Recommended For You'), findsOneWidget);
      expect(find.text('Our Social Links'), findsOneWidget);
      expect(find.text('Discord'), findsOneWidget);
      expect(find.text('Telegram'), findsOneWidget);
      expect(find.text('AniTrack Supporter Pro'), findsOneWidget);

      // Verify Ad card is pinned in the bottom-right corner on desktop
      final fixedAdFinder = find.byKey(const ValueKey('desktop_fixed_bottom_right_ad'));
      expect(fixedAdFinder, findsOneWidget);
      final adRectBefore = tester.getRect(fixedAdFinder);
      expect(adRectBefore.left, greaterThan(900.0));
      expect(adRectBefore.bottom, lessThanOrEqualTo(900.0));

      // Scrolling right-sidebar recommendations/links must keep the bottom-right Ad card fixed
      await tester.drag(find.text('Recommended For You'), const Offset(0, -160));
      await tester.pumpAndSettle();
      final adRectAfter = tester.getRect(fixedAdFinder);
      expect(adRectAfter.top, equals(adRectBefore.top));
      expect(adRectAfter.bottom, equals(adRectBefore.bottom));

      // Switch to mobile viewport and confirm sidebar section renders at bottom without overflow
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpAndSettle();
      expect(find.text('Recommended For You'), findsOneWidget);
      expect(find.text('Our Social Links'), findsOneWidget);
      expect(find.text('AniTrack Supporter Pro'), findsOneWidget);
    });
  });
}
