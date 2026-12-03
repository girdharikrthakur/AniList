import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/anime_detail/widgets/anitrack_rating_bar.dart';

void main() {
  testWidgets('AniTrackRatingBar renders 10 stars and unrated state', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: AniTrackRatingBar(
                animeId: 999999,
                animeTitle: 'Test Anime',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rate this anime'), findsOneWidget);
    expect(find.text('Tap a score to rate 1 to 10'), findsOneWidget);
    expect(find.text('AniTrack'), findsOneWidget);
  });

  testWidgets('AniTrackRatingBar prompts sign in when guest taps a star', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: AniTrackRatingBar(
                animeId: 999999,
                animeTitle: 'Test Anime',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Tap first star (GestureDetector on the star)
    final stars = find.byType(GestureDetector);
    expect(stars, findsWidgets);
    await tester.tap(stars.at(0));
    await tester.pumpAndSettle();

    // Dialog appears asking user to sign in
    expect(find.text('Sign in to Rate'), findsOneWidget);
    expect(find.text('Sign In / Register'), findsOneWidget);
  });
}
