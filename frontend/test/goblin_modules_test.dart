import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/goblin_conspiracy/models/goblin_conspiracy_models.dart';
import 'package:anitrack/features/goblin_conspiracy/providers/goblin_conspiracy_provider.dart';
import 'package:anitrack/features/goblin_conspiracy/screens/goblin_conspiracy_screen.dart';
import 'package:anitrack/features/goblin_list/models/goblin_list_models.dart';
import 'package:anitrack/features/goblin_list/providers/goblin_list_provider.dart';
import 'package:anitrack/features/goblin_list/screens/goblin_list_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/anime_card.dart';
import 'package:anitrack/shared/widgets/anime_card_compact.dart';
import 'package:anitrack/shared/widgets/goblin_icons.dart';

void main() {
  test('FeatureFlagsState resolves all Goblin master and sub-section flags', () {
    const state = FeatureFlagsState(flags: {
      'page_goblin_list_enabled': false,
      'goblin_list_hero_enabled': false,
      'goblin_list_hidden_gems_enabled': false,
      'page_goblin_conspiracy_enabled': true,
      'goblin_conspiracy_game_enabled': false,
      'goblin_conspiracy_reactions_enabled': false,
    });

    expect(state.isGoblinListEnabled, isFalse);
    expect(state.isGoblinListHeroEnabled, isFalse);
    expect(state.isGoblinListWeeklyPicksEnabled, isTrue);
    expect(state.isGoblinListHiddenGemsEnabled, isFalse);
    expect(state.isGoblinListArchivesEnabled, isTrue);

    expect(state.isGoblinConspiracyEnabled, isTrue);
    expect(state.isGoblinConspiracyGameEnabled, isFalse);
    expect(state.isGoblinConspiracyStoriesEnabled, isTrue);
    expect(state.isGoblinConspiracyReactionsEnabled, isFalse);
  });

  testWidgets('GoblinListScreen renders hero, edition switcher, filters, and verdict sheet',
      (tester) async {
    const sample = GoblinListPublicData(
      sectionsEnabled: {
        'hero': true,
        'weekly_picks': true,
        'hidden_gems': true,
        'archives': true,
      },
      selectedWeek: '2026-W50',
      weeks: ['2026-W50', '2026-W49'],
      heroPick: GoblinListEntryModel(
        id: 1,
        animeId: 101,
        animeTitle: 'Dungeon Meshi',
        weekLabel: '2026-W50',
        category: 'weekly_pick',
        isHero: true,
        goblinVerdict: 'Top-tier dungeon cooking chaos with crisp animation.',
        chaosScore: 94,
        animeScore: 8.8,
        animeEpisodes: 24,
        bingeMinutesEstimate: 576,
      ),
      items: [
        GoblinListEntryModel(
          id: 1,
          animeId: 101,
          animeTitle: 'Dungeon Meshi',
          weekLabel: '2026-W50',
          category: 'weekly_pick',
          isHero: true,
          goblinVerdict: 'Top-tier dungeon cooking chaos with crisp animation.',
          chaosScore: 94,
        ),
        GoblinListEntryModel(
          id: 2,
          animeId: 202,
          animeTitle: 'Odd Taxi',
          weekLabel: '2026-W50',
          category: 'hidden_gem',
          goblinVerdict: 'Tightly woven mystery with zero filler frames.',
          chaosScore: 89,
        ),
      ],
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goblinListProvider.overrideWith((ref, _) async => sample),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const GoblinListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('GOBLIN DROP // 2026-W50'), findsOneWidget);
    expect(find.byType(AnimeCard), findsWidgets);
    expect(find.text('Dungeon Meshi'), findsWidgets);
    expect(find.text('Odd Taxi'), findsOneWidget);
    expect(find.text('2026-W49'), findsOneWidget);

    // Toggle to List View reusing shared AnimeCardCompact
    await tester.tap(find.byTooltip('List View'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(AnimeCardCompact), findsWidgets);

    await tester.tap(find.text('Read Verdict').first);
    await tester.pumpAndSettle();
    expect(find.text('Open Anime Details'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Narrow mobile check
    await tester.binding.setSurfaceSize(const Size(320, 700));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('GoblinConspiracyScreen solves Red-Yarn puzzle and reveals redacted memo',
      (tester) async {
    const sampleCase = GoblinConspiracyCaseModel(
      id: 7,
      slug: 'test-case',
      caseNumber: 'CASE-01',
      title: 'The Budget Heist',
      codename: 'RAMEN_OPS',
      briefing: 'Connect matching evidence nodes.',
      confessionEpilogue: 'Goblin Snib confessed to buying noodles.',
      timeLimitSeconds: 0,
      isDaily: true,
      nodes: [
        GoblinPuzzleNodeModel(id: 'op_1', column: 0, label: 'Snib', tag: 'OPERATIVE'),
        GoblinPuzzleNodeModel(id: 'ev_1', column: 1, label: 'Ramen Bill', tag: 'EVIDENCE'),
        GoblinPuzzleNodeModel(id: 'tg_1', column: 2, label: 'OP Budget', tag: 'TARGET'),
        GoblinPuzzleNodeModel(id: 'op_2', column: 0, label: 'Grik', tag: 'OPERATIVE'),
      ],
      links: [
        GoblinPuzzleLinkModel(fromId: 'op_1', toId: 'ev_1'),
        GoblinPuzzleLinkModel(fromId: 'ev_1', toId: 'tg_1'),
      ],
    );

    const sampleStory = GoblinConspiracyStoryModel(
      id: 11,
      issueNumber: 'MEMO-01',
      title: 'Why Cliffhangers Never Stop',
      department: 'Timing Guild',
      clearanceLevel: 'TOP SECRET',
      summary: 'Stopwatch memo leak.',
      body: 'Full body text explaining the piano chord cutoff.',
      redactedSecret: 'Episode 12 is three flashbacks.',
      credibleVotes: 5,
      tinfoilVotes: 2,
    );

    const data = GoblinConspiracyPublicData(
      sectionsEnabled: {
        'game': true,
        'daily_challenge': true,
        'stories': true,
        'reactions': true,
      },
      dailyCase: sampleCase,
      cases: [sampleCase],
      stories: [sampleStory],
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goblinConspiracyProvider.overrideWith((ref) async => data),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const GoblinConspiracyScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('The Budget Heist'), findsOneWidget);
    expect(find.text('1. WHO?'), findsOneWidget);
    expect(find.text('2. TRICK?'), findsOneWidget);
    expect(find.text('3. SPOT?'), findsOneWidget);

    // Tap Snib -> verify kid-friendly guided prompt directs to TRICK in Column 2
    await tester.tap(find.text('Snib'));
    await tester.pump();
    expect(find.textContaining('now tap the matching TRICK in Column 2!'), findsOneWidget);
    await tester.tap(find.text('Ramen Bill'));
    await tester.pump();
    await tester.tap(find.text('Ramen Bill'));
    await tester.pump();
    await tester.tap(find.text('OP Budget'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));

    expect(find.text('MYSTERY SOLVED!'), findsWidgets);
    expect(find.text('Goblin Snib confessed to buying noodles.'), findsOneWidget);

    // Switch to Goblin Gossip tab and reveal secret note
    await tester.tap(find.text('Goblin Gossip (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Why Cliffhangers Never Stop'), findsOneWidget);
    expect(find.text('Episode 12 is three flashbacks.'), findsNothing);

    await tester.tap(find.text('SECRET NOTE — TAP TO PEEK!'));
    await tester.pumpAndSettle();
    expect(find.text('Episode 12 is three flashbacks.'), findsOneWidget);

    // Dispose cleanly to cancel timers
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('GoblinListScreen switches admin-configured tabs, per-tab heroes, and section layouts',
      (tester) async {
    const pickA = GoblinListEntryModel(
      id: 10,
      sectionId: 100,
      animeId: 301,
      animeTitle: 'Frieren',
      weekLabel: '2026-W51',
      category: 'weekly_pick',
      goblinVerdict: 'Masterclass fantasy pacing with zero wasted beats.',
      chaosScore: 95,
    );
    const pickB = GoblinListEntryModel(
      id: 11,
      sectionId: 101,
      animeId: 302,
      animeTitle: 'Bocchi the Rock',
      weekLabel: '2026-W51',
      category: 'hidden_gem',
      goblinVerdict: 'Pure comedic anxiety turned into concert magic.',
      chaosScore: 92,
    );
    const pickC = GoblinListEntryModel(
      id: 12,
      sectionId: 200,
      animeId: 303,
      animeTitle: 'Orb: On the Movements of the Earth',
      weekLabel: '2026-W51',
      category: 'zero_filler',
      goblinVerdict: 'Every episode pushes the astronomical conspiracy forward.',
      chaosScore: 96,
    );

    const multiTabData = GoblinListPublicData(
      sectionsEnabled: {
        'hero': true,
        'weekly_picks': true,
        'hidden_gems': true,
        'archives': true,
      },
      selectedWeek: '2026-W51',
      weeks: ['2026-W51'],
      activeTabSlug: 'weekly-drops',
      tabs: [
        GoblinListTabModel(
          id: 1,
          slug: 'weekly-drops',
          title: 'Weekly Drops',
          iconKey: 'flame',
          sortOrder: 1,
          heroEnabled: true,
          heroBadge: 'TAB 1 SPOTLIGHT',
          heroTitle: 'Winter Watch Queue Hero',
          heroSubtitle: 'Handpicked premiere chaos for this week.',
          heroAnimeId: 301,
          heroCtaLabel: 'Inspect Pick',
          sections: [
            GoblinListSectionModel(
              id: 100,
              tabId: 1,
              title: 'Friday Marathon Rail',
              subtitle: 'Swipe through top weekend queues',
              layoutStyle: 'rail',
              sortOrder: 1,
              items: [pickA],
            ),
            GoblinListSectionModel(
              id: 101,
              tabId: 1,
              title: 'Hidden Vault Grid',
              layoutStyle: 'grid',
              sortOrder: 2,
              items: [pickB],
            ),
          ],
        ),
        GoblinListTabModel(
          id: 2,
          slug: 'zero-filler-vault',
          title: 'Zero-Filler Vault',
          iconKey: 'goblin_king',
          sortOrder: 2,
          heroEnabled: true,
          heroBadge: 'ZERO FILLER HERO',
          heroTitle: 'Locked Narrative Masterpieces',
          heroSubtitle: 'Zero recap episodes guaranteed.',
          heroAnimeId: 303,
          sections: [
            GoblinListSectionModel(
              id: 200,
              tabId: 2,
              title: 'Ranked Must-Watch',
              layoutStyle: 'ranked',
              sortOrder: 1,
              items: [pickC],
            ),
          ],
        ),
      ],
      items: [pickA, pickB, pickC],
    );

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goblinListProvider.overrideWith((ref, _) async => multiTabData),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const GoblinListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Weekly Drops'), findsOneWidget);
    expect(find.text('Zero-Filler Vault'), findsOneWidget);
    expect(find.text('Winter Watch Queue Hero'), findsOneWidget);
    expect(find.text('Friday Marathon Rail'), findsOneWidget);
    expect(find.text('Hidden Vault Grid'), findsOneWidget);
    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Bocchi the Rock'), findsOneWidget);
    expect(find.byType(AnimeCard), findsWidgets);

    // Switch to second admin tab
    await tester.tap(find.text('Zero-Filler Vault'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Locked Narrative Masterpieces'), findsOneWidget);
    expect(find.text('Ranked Must-Watch'), findsOneWidget);
    expect(find.text('Orb: On the Movements of the Earth'), findsOneWidget);
    expect(find.text('Friday Marathon Rail'), findsNothing);

    // Switch to List View cleanly
    await tester.tap(find.byTooltip('List View'));
    await tester.pumpAndSettle();
    expect(find.byType(AnimeCardCompact), findsOneWidget);
    expect(find.text('Orb: On the Movements of the Earth'), findsOneWidget);

    // Empty newly-created Goblin List tab shows clean empty state without hardcoded pill buttons
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('fresh-tab-scope'),
        overrides: [
          goblinListProvider.overrideWith(
            (ref, _) async => const GoblinListPublicData(
              sectionsEnabled: {'hero': true, 'weekly_picks': true, 'hidden_gems': true},
              activeTabSlug: 'fresh-tab',
              tabs: [GoblinListTabModel(id: 9, slug: 'fresh-tab', title: 'Fresh Picks')],
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const GoblinListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fresh Picks'), findsOneWidget);
    expect(find.text('All Drops'), findsNothing);
    expect(find.text('No Picks in Fresh Picks Yet'), findsOneWidget);

    // Narrow mobile check
    await tester.binding.setSurfaceSize(const Size(320, 700));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('GoblinTabIcon renders all Goblin kin, weapons, and relic vector icons cleanly',
      (tester) async {
    final allKeys = [
      'crest',
      'flame',
      'compass',
      'bolt',
      'bookmark',
      'layers',
      'conspiracy_web',
      ...GoblinTabIcon.customVectorKeys,
    ];
    expect(allKeys.length, greaterThanOrEqualTo(30));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme(),
        home: Scaffold(
          body: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in allKeys)
                GoblinTabIcon(iconKey: key, size: 22),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(GoblinTabIcon), findsNWidgets(allKeys.length));
  });
}
