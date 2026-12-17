import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/features/anime_detail/providers/anime_detail_provider.dart';
import 'package:anitrack/features/anime_detail/widgets/anime_detail_sidebar_section.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';

void main() {
  group('Detail Sidebar Layout, Social Brand Icons & Dual Ad Configs', () {
    test('FeatureFlagsState resolves primary, secondary, and builtin ad slots', () {
      const primaryPayload = {'title': 'Primary Ad', 'subtitle': 'Slot 1'};
      const secondaryPayload = {'title': 'Secondary Ad', 'subtitle': 'Slot 2'};

      const flagsPrimary = FeatureFlagsState(
        flags: {
          'detail_sidebar_ad_payload': primaryPayload,
          'detail_sidebar_ad_secondary_payload': secondaryPayload,
          'detail_sidebar_ad_default_slot': 'primary',
        },
      );
      expect(flagsPrimary.detailSidebarAdDefaultSlot, 'primary');
      expect(flagsPrimary.detailSidebarAdPayload?['title'], 'Primary Ad');

      const flagsSecondary = FeatureFlagsState(
        flags: {
          'detail_sidebar_ad_payload': primaryPayload,
          'detail_sidebar_ad_secondary_payload': secondaryPayload,
          'detail_sidebar_ad_default_slot': 'secondary',
        },
      );
      expect(flagsSecondary.detailSidebarAdDefaultSlot, 'secondary');
      expect(flagsSecondary.detailSidebarAdPayload?['title'], 'Secondary Ad');

      const flagsBuiltin = FeatureFlagsState(
        flags: {
          'detail_sidebar_ad_payload': primaryPayload,
          'detail_sidebar_ad_secondary_payload': secondaryPayload,
          'detail_sidebar_ad_default_slot': 'builtin',
        },
      );
      expect(flagsBuiltin.detailSidebarAdDefaultSlot, 'builtin');
      expect(flagsBuiltin.detailSidebarAdPayload, isNull);
    });

    testWidgets('Mobile sidebar fits 3 cards in a row & desktop sidebar uses 2 compact columns with brand social icons', (tester) async {
      final sampleRecs = List.generate(
        6,
        (i) => AnimeModel(
          id: 100 + i,
          titleRomaji: 'Anime Title $i',
          titleEnglish: 'Anime Title $i',
          format: 'TV',
          episodes: 12,
          seasonYear: 2024,
          genres: const ['Action'],
          avgScore: 84.0,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          animeDetailRecommendationsProvider(1).overrideWith((ref) async => sampleRecs),
        ],
      );
      addTearDown(container.dispose);

      // 1. Mobile mode (isDesktopSidebar: false) at ~360px phone width
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  width: 328,
                  child: AnimeDetailSidebarSection(
                    animeId: 1,
                    isDesktopSidebar: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      // Verify first 3 AnimeCards align in the exact same first row on mobile
      final card0 = tester.getTopLeft(find.byType(AnimeCard).at(0));
      final card1 = tester.getTopLeft(find.byType(AnimeCard).at(1));
      final card2 = tester.getTopLeft(find.byType(AnimeCard).at(2));
      final card3 = tester.getTopLeft(find.byType(AnimeCard).at(3));
      expect(card0.dy, equals(card1.dy));
      expect(card1.dy, equals(card2.dy));
      expect(card3.dy, greaterThan(card0.dy));

      // Verify CustomPaint brand logos render for social links
      expect(find.byType(CustomPaint), findsWidgets);

      // Verify all 6 mobile social links render in a single horizontal row
      const socialNames = [
        'Discord',
        'X / Twitter',
        'YouTube',
        'Instagram',
        'Reddit',
        'Telegram',
      ];
      final firstSocialDy = tester.getTopLeft(find.text(socialNames.first)).dy;
      for (final name in socialNames) {
        expect(
          tester.getTopLeft(find.text(name)).dy,
          closeTo(firstSocialDy, 2.0),
          reason: '$name should align on the same single row on mobile',
        );
      }

      // 2. Desktop sidebar mode (isDesktopSidebar: true) with narrower 245px width (-10%) -> 2 cover-only columns
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 245,
                  child: AnimeDetailSidebarSection(
                    animeId: 1,
                    isDesktopSidebar: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dCard0 = tester.getTopLeft(find.byType(AnimeCard).at(0));
      final dCard1 = tester.getTopLeft(find.byType(AnimeCard).at(1));
      final dCard2 = tester.getTopLeft(find.byType(AnimeCard).at(2));
      expect(dCard0.dy, equals(dCard1.dy));
      expect(dCard2.dy, greaterThan(dCard0.dy));

      final firstDesktopCard = tester.widget<AnimeCard>(find.byType(AnimeCard).first);
      expect(firstDesktopCard.coverOnly, isTrue);
      expect(firstDesktopCard.showDetailsOnHover, isTrue);

      final hoverOverlayTitle = find.descendant(
        of: find.byType(AnimeCard).first,
        matching: find.text(firstDesktopCard.anime.displayTitle),
      );
      expect(hoverOverlayTitle, findsNothing);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(AnimeCard).first));
      await tester.pumpAndSettle();
      expect(hoverOverlayTitle, findsOneWidget);

      // Verify desktop sidebar keeps 3x2 social links grid
      final dDiscordDy = tester.getTopLeft(find.text('Discord')).dy;
      final dInstagramDy = tester.getTopLeft(find.text('Instagram')).dy;
      expect(dInstagramDy, greaterThan(dDiscordDy));
    });
  });
}
