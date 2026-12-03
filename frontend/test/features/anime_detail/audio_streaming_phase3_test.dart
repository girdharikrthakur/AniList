import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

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
    });
  });
}
