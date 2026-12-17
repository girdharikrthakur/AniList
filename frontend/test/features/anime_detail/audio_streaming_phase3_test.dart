import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

class _TestSubsNotifier extends AnimeNotificationSubsNotifier {
  _TestSubsNotifier(super.ref);

  @override
  Future<void> syncFromServer({bool force = false}) async {}
}

class _TestPrefsNotifier extends UserPreferencesNotifier {
  _TestPrefsNotifier(super.ref, UserPreferences initial) {
    state = initial;
  }
}

void main() {
  group('Phase 3 Regional Audio & Legal Streaming UI', () {
    test('AnimeModel parses available_languages, watch_platforms & regionalDubCodes', () {
      final model = AnimeModel.fromJson({
        'id': 101,
        'title_romaji': 'Solo Leveling',
        'title_english': 'Solo Leveling',
        'available_languages': ['Japanese', 'English', 'Hindi', 'Tamil', 'Telugu'],
        'watch_platforms': ['Crunchyroll', 'Muse Asia'],
      });

      expect(model.availableLanguages, ['Japanese', 'English', 'Hindi', 'Tamil', 'Telugu']);
      expect(model.watchPlatforms, ['Crunchyroll', 'Muse Asia']);
      expect(model.regionalDubCodes, ['EN', 'HI', 'TA', 'TE']);
    });

    test('StreamingLinkModel & AudioTrackModel parse regional & free AVOD metadata', () {
      final link = StreamingLinkModel.fromJson({
        'id': 1,
        'site': 'Muse Asia',
        'url': 'https://www.youtube.com/@MuseAsia',
        'type': 'STREAMING',
        'region_codes': 'IN,ASIA',
        'is_free_with_ads': true,
        'audio_languages': ['Japanese', 'Hindi'],
      });
      expect(link.isWatchPlatform, isTrue);
      expect(link.isFreeWithAds, isTrue);
      expect(link.regionCodes, 'IN,ASIA');
      expect(link.audioLanguages, ['Japanese', 'Hindi']);

      final track = AudioTrackModel.fromJson({
        'id': 2,
        'language': 'Hindi',
        'dub_status': 'SIMULDUB',
        'platform': 'Crunchyroll',
        'verified_source': 'admin_verified',
      });
      expect(track.language, 'Hindi');
      expect(track.dubStatus, 'SIMULDUB');
      expect(track.platform, 'Crunchyroll');
    });

    testWidgets('AnimeCard renders compact regional dub badge without overflow or emojis', (tester) async {
      final anime = AnimeModel(
        id: 102,
        titleRomaji: 'Frieren',
        titleEnglish: 'Frieren: Beyond Journey\'s End',
        format: 'TV',
        episodes: 28,
        avgScore: 9.1,
        availableLanguages: const ['Hindi', 'Tamil', 'Telugu', 'Japanese'],
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 180,
              height: 360,
              child: AnimeCard(
                anime: anime,
                onTap: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('HI · TA · TE'), findsOneWidget);
      // Positioned in fixed top-left row alongside TV format badge
      expect(
        tester.getTopLeft(find.text('HI · TA · TE')).dy,
        moreOrLessEquals(tester.getTopLeft(find.text('TV')).dy, epsilon: 2.0),
      );
    });

    test('AnimeModel.coverDubCodes enforces selected dub language or returns empty', () {
      const enOnly = AnimeModel(
        id: 201,
        titleRomaji: 'Dan Da Dan',
        availableLanguages: ['Japanese', 'English'],
      );
      expect(enOnly.coverDubCodes('all'), ['EN']);
      expect(enOnly.coverDubCodes('EN'), ['EN']);
      expect(enOnly.coverDubCodes('JA'), ['JA']);
      expect(enOnly.coverDubCodes('HI'), isEmpty);
      expect(enOnly.coverDubCodes('off'), isEmpty);
    });

    testWidgets('AnimeCard renders availableEpisodes fallback & respects coverDubLanguage setting', (tester) async {
      const releasingWithEn = AnimeModel(
        id: 202,
        titleRomaji: 'One Piece',
        titleEnglish: 'ONE PIECE',
        status: 'RELEASING',
        format: 'TV',
        episodes: null,
        availableEpisodes: 1122,
        avgScore: 8.8,
        availableLanguages: ['Japanese', 'English'],
      );

      // Selected Hindi dub -> NOT available -> hide badge completely
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope-hi'),
          overrides: [
            animeNotificationSubsProvider.overrideWith((ref) => _TestSubsNotifier(ref)),
            userPreferencesProvider.overrideWith(
              (ref) => _TestPrefsNotifier(ref, const UserPreferences(coverDubLanguage: 'HI')),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 180,
                height: 360,
                child: AnimeCard(anime: releasingWithEn, onTap: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('1122 eps'), findsOneWidget);
      expect(find.text('HI'), findsNothing);
      expect(find.text('EN'), findsNothing);

      // Selected English dub -> available -> render EN at fixed top-left beside TV
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('scope-en'),
          overrides: [
            animeNotificationSubsProvider.overrideWith((ref) => _TestSubsNotifier(ref)),
            userPreferencesProvider.overrideWith(
              (ref) => _TestPrefsNotifier(ref, const UserPreferences(coverDubLanguage: 'EN')),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SizedBox(
                width: 180,
                height: 360,
                child: AnimeCard(anime: releasingWithEn, onTap: () {}),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('EN'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('EN')).dy,
        moreOrLessEquals(tester.getTopLeft(find.text('TV')).dy, epsilon: 2.0),
      );
    });
  });
}
