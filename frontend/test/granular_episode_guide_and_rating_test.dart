import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/anime_detail/models/episode_note_model.dart';
import 'package:anitrack/features/anime_detail/providers/episode_notes_provider.dart';
import 'package:anitrack/features/anime_detail/widgets/episode_rating_modal.dart';
import 'package:anitrack/features/anime_detail/widgets/smart_episode_guide.dart';

void main() {
  const sampleAnime = AnimeDetailModel(
    id: 501,
    titleRomaji: 'Attack on Titan Final Season',
    titleEnglish: 'Attack on Titan Final Season',
    episodes: 16,
    duration: 24,
    episodesList: [
      EpisodeItemModel(
        id: 1,
        number: 1,
        title: 'The Other Side of the Sea',
        isFiller: false,
        isRecap: false,
        airDate: 'Dec 7, 2020',
      ),
      EpisodeItemModel(
        id: 2,
        number: 2,
        title: 'Midnight Train',
        isFiller: true,
        isRecap: false,
        airDate: 'Dec 14, 2020',
      ),
      EpisodeItemModel(
        id: 3,
        number: 3,
        title: 'Special Recap',
        isFiller: false,
        isRecap: true,
        airDate: 'Dec 21, 2020',
      ),
    ],
  );

  group('EpisodeRatingModal — Granular UI & Interaction Tests', () {
    testWidgets('Renders initial score badge, stars, slider, and verdict label', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const Scaffold(
            body: EpisodeRatingModal(
              animeId: 501,
              episodeNumber: 1,
              episodeTitle: 'The Other Side of the Sea',
              initialRating: 8.5,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check title and score badge
      expect(find.text('The Other Side of the Sea'), findsOneWidget);
      expect(find.text('8.5'), findsOneWidget);
      expect(find.text(' / 10'), findsOneWidget);
      expect(find.text('Amazing'), findsOneWidget);

      // Verify action buttons
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Save Rating'), findsOneWidget);
    });

    testWidgets('High rating reflects Masterpiece verdict and score', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme(),
          home: const Scaffold(
            body: EpisodeRatingModal(
              animeId: 501,
              episodeNumber: 1,
              initialRating: 9.5,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('9.5'), findsOneWidget);
      expect(find.text('Masterpiece'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.byType(GestureDetector), findsWidgets);
    });
  });

  group('SmartEpisodeGuide — Rating Pill Presence vs Absence in View', () {
    testWidgets('Episode row shows gold rating badge when rated, hides it when unrated', (tester) async {
      // Ep 1 is rated 9.0; Ep 2 has no note/rating
      final mockNotes = <EpisodeNoteModel>[
        EpisodeNoteModel(
          id: 1,
          userId: 1,
          animeId: 501,
          episodeNumber: 1,
          rating: 9.0,
          noteText: 'Peak fiction episode',
          createdAt: DateTime(2024, 1, 1),
          updatedAt: DateTime(2024, 1, 1),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeEpisodeNotesProvider(501).overrideWith((ref) async => mockNotes),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: SmartEpisodeGuide(
                  anime: sampleAnime,
                  currentProgress: 1,
                  isInWatchlist: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Episode 1 must display '9.0' rating badge
      expect(find.text('9.0'), findsOneWidget);

      // Canon / Filler / Recap tags must be present
      expect(find.text('CANON'), findsOneWidget);
      expect(find.text('FILLER'), findsOneWidget);
      expect(find.text('RECAP'), findsOneWidget);

      // Episode row button should have rated tooltip
      expect(find.byTooltip('Rated 9.0 / 10'), findsOneWidget);
      expect(find.byTooltip('Rate Episode'), findsNWidgets(2)); // Ep 2 and Ep 3
    });

    testWidgets('Auto-Advance past fillers toggle switches state', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            animeEpisodeNotesProvider(501).overrideWith((ref) async => const <EpisodeNoteModel>[]),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: SmartEpisodeGuide(
                  anime: sampleAnime,
                  currentProgress: 0,
                  isInWatchlist: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Skip Fillers button must be present since fillerCount > 0
      expect(find.text('Skip Fillers'), findsOneWidget);

      // Tap to toggle Auto-Skip Fillers
      await tester.tap(find.text('Skip Fillers'));
      await tester.pumpAndSettle();

      // Notification displayed
      expect(find.text('Auto-skip fillers enabled'), findsOneWidget);
    });
  });
}
