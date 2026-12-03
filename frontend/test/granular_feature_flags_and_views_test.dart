import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/widgets/launch_ad_dialog.dart';

class MockFeatureFlagsNotifier extends FeatureFlagsNotifier {
  MockFeatureFlagsNotifier(Map<String, dynamic> initialFlags) : super(Dio()) {
    state = FeatureFlagsState(flags: initialFlags, isLoading: false);
  }

  @override
  Future<void> loadFlags() async {}

  void updateFlag(String key, dynamic val) {
    final next = Map<String, dynamic>.from(state.flags);
    next[key] = val;
    state = state.copyWith(flags: next);
  }
}

void main() {
  group('Granular Feature Flags — Unit Verification for Every Single Flag', () {
    test('Defaults: all standard features enabled, ad & maintenance disabled', () {
      const defaultState = FeatureFlagsState(flags: {});

      // Launch ad & maintenance should default to false
      expect(defaultState.isLaunchAdEnabled, isFalse);
      expect(defaultState.isMaintenanceMode, isFalse);

      // Core sections default to true
      expect(defaultState.isSectionEnabled('spotlight'), isTrue);
      expect(defaultState.isSectionEnabled('hall_of_fame'), isTrue);
      expect(defaultState.isSectionEnabled('recommendations'), isTrue);
      expect(defaultState.isSectionEnabled('trending'), isTrue);
      expect(defaultState.isSectionEnabled('seasonal'), isTrue);
      expect(defaultState.isSectionEnabled('top_rated'), isTrue);

      // Detail features default to true
      expect(defaultState.isFeatureEnabled('binge_planner'), isTrue);
      expect(defaultState.isFeatureEnabled('franchise_graph'), isTrue);
      expect(defaultState.isFeatureEnabled('theme_vault'), isTrue);
      expect(defaultState.isFeatureEnabled('manga_bridge'), isTrue);
      expect(defaultState.isFeatureEnabled('creator_studio'), isTrue);
      expect(defaultState.isFeatureEnabled('journey_receipt'), isTrue);
      expect(defaultState.isFeatureEnabled('calendar_sync'), isTrue);

      // Pages default to true
      expect(defaultState.isPageEnabled('schedule'), isTrue);
      expect(defaultState.isPageEnabled('tournaments'), isTrue);
      expect(defaultState.isPageEnabled('tier_list'), isTrue);
      expect(defaultState.isPageEnabled('compare'), isTrue);
      expect(defaultState.isPageEnabled('watch_party'), isTrue);
      expect(defaultState.isFeatureEnabled('vibe_search'), isTrue);
    });

    test('Granular flag negation: setting false strictly turns OFF each specific flag', () {
      final disabledFlags = <String, dynamic>{
        'feature_launch_ad_enabled': false,
        'maintenance_mode': true,
        'section_spotlight_enabled': false,
        'section_hall_of_fame_enabled': false,
        'section_recommendations_enabled': false,
        'section_trending_enabled': false,
        'section_seasonal_enabled': false,
        'section_top_rated_enabled': false,
        'feature_binge_planner_enabled': false,
        'feature_franchise_graph_enabled': false,
        'feature_theme_vault_enabled': false,
        'feature_manga_bridge_enabled': false,
        'feature_creator_studio_enabled': false,
        'feature_journey_receipt_enabled': false,
        'feature_calendar_sync_enabled': false,
        'page_schedule_enabled': false,
        'page_tournaments_enabled': false,
        'page_tier_list_enabled': false,
        'page_compare_enabled': false,
        'page_watch_party_enabled': false,
        'feature_vibe_search_enabled': false,
      };

      final state = FeatureFlagsState(flags: disabledFlags);

      expect(state.isLaunchAdEnabled, isFalse);
      expect(state.isMaintenanceMode, isTrue);

      expect(state.isSectionEnabled('spotlight'), isFalse);
      expect(state.isSectionEnabled('hall_of_fame'), isFalse);
      expect(state.isSectionEnabled('recommendations'), isFalse);
      expect(state.isSectionEnabled('trending'), isFalse);
      expect(state.isSectionEnabled('seasonal'), isFalse);
      expect(state.isSectionEnabled('top_rated'), isFalse);

      expect(state.isFeatureEnabled('binge_planner'), isFalse);
      expect(state.isFeatureEnabled('franchise_graph'), isFalse);
      expect(state.isFeatureEnabled('theme_vault'), isFalse);
      expect(state.isFeatureEnabled('manga_bridge'), isFalse);
      expect(state.isFeatureEnabled('creator_studio'), isFalse);
      expect(state.isFeatureEnabled('journey_receipt'), isFalse);
      expect(state.isFeatureEnabled('calendar_sync'), isFalse);

      expect(state.isPageEnabled('schedule'), isFalse);
      expect(state.isPageEnabled('tournaments'), isFalse);
      expect(state.isPageEnabled('tier_list'), isFalse);
      expect(state.isPageEnabled('compare'), isFalse);
      expect(state.isPageEnabled('watch_party'), isFalse);
      expect(state.isFeatureEnabled('vibe_search'), isFalse);
    });

    test('Admin canonical Discover section keys map cleanly to client section checks', () {
      const adminControlledState = FeatureFlagsState(
        flags: {
          'section_hero_slideshow_enabled': false,
          'section_podium_enabled': false,
          'section_recommendations_rail_enabled': false,
          'section_schedule_bar_enabled': false,
          'section_genre_rails_enabled': false,
        },
      );

      expect(adminControlledState.isSectionEnabled('spotlight'), isFalse);
      expect(adminControlledState.isSectionEnabled('hall_of_fame'), isFalse);
      expect(adminControlledState.isSectionEnabled('recommendations'), isFalse);
      expect(adminControlledState.isSectionEnabled('schedule_bar'), isFalse);
      expect(adminControlledState.isSectionEnabled('genre_rails'), isFalse);
    });

    test('Granular flag activation: setting true turns ON each specific flag', () {
      final enabledFlags = <String, dynamic>{
        'feature_launch_ad_enabled': true,
        'launch_ad_payload': {
          'title': 'AniTrack Pro Exclusive',
          'description': 'Enjoy ad-free streaming sync',
          'cta_text': 'Explore Pro',
        },
        'maintenance_mode': false,
        'section_spotlight_enabled': true,
        'feature_binge_planner_enabled': true,
      };

      final state = FeatureFlagsState(flags: enabledFlags);
      expect(state.isLaunchAdEnabled, isTrue);
      expect(state.launchAdPayload?['title'], equals('AniTrack Pro Exclusive'));
      expect(state.isMaintenanceMode, isFalse);
      expect(state.isSectionEnabled('spotlight'), isTrue);
      expect(state.isFeatureEnabled('binge_planner'), isTrue);
    });
  });

  group('LaunchAdDialog — Granular View Presence vs Absence Tests', () {
    testWidgets('When feature_launch_ad_enabled is FALSE, dialog is NOT shown in view', (tester) async {
      late MockFeatureFlagsNotifier notifier;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith((ref) {
              notifier = MockFeatureFlagsNotifier({'feature_launch_ad_enabled': false});
              return notifier;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  return Center(
                    child: ElevatedButton(
                      onPressed: () => LaunchAdDialog.checkAndShow(context, ref),
                      child: const Text('App Launch Trigger'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Trigger app launch ad check
      await tester.tap(find.text('App Launch Trigger'));
      await tester.pumpAndSettle();

      // Verify LaunchAdDialog is completely absent and unmounted from view
      expect(find.byType(LaunchAdDialog), findsNothing);
      expect(find.text('App Launch Trigger'), findsOneWidget);
    });

    testWidgets('When feature_launch_ad_enabled is TRUE, dialog renders with payload', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith((ref) {
              return MockFeatureFlagsNotifier({
                'feature_launch_ad_enabled': true,
                'launch_ad_payload': {
                  'title': 'Winter Season Launch Event',
                  'subtitle': 'Join the watch party with 5,000 other fans!',
                  'action_label': 'Join Now',
                },
              });
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  return Center(
                    child: ElevatedButton(
                      onPressed: () => LaunchAdDialog.checkAndShow(context, ref),
                      child: const Text('App Launch Trigger'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Trigger app launch ad check
      await tester.tap(find.text('App Launch Trigger'));
      await tester.pumpAndSettle();

      // Verify LaunchAdDialog is mounted and visible
      expect(find.byType(LaunchAdDialog), findsOneWidget);
      expect(find.text('Winter Season Launch Event'), findsOneWidget);
      expect(find.text('Join the watch party with 5,000 other fans!'), findsOneWidget);
      expect(find.text('Join Now'), findsOneWidget);

      // Dismiss dialog
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.byType(LaunchAdDialog), findsNothing);
    });
  });

  group('Granular Reactive View Toggling Test (Live Rebuild without Restart)', () {
    testWidgets('Mutating flag from ON to OFF immediately removes component from view', (tester) async {
      late MockFeatureFlagsNotifier notifier;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith((ref) {
              notifier = MockFeatureFlagsNotifier({
                'feature_creator_studio_enabled': true,
                'section_spotlight_enabled': true,
              });
              return notifier;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final flags = ref.watch(featureFlagsProvider);
                  return Column(
                    children: [
                      if (flags.isFeatureEnabled('creator_studio'))
                        const Text('Creator Studio Button Active'),
                      if (flags.isSectionEnabled('spotlight'))
                        const Text('Spotlight Hero Carousel Active'),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Both components initially mounted
      expect(find.text('Creator Studio Button Active'), findsOneWidget);
      expect(find.text('Spotlight Hero Carousel Active'), findsOneWidget);

      // Live mutation: Turn creator_studio OFF
      notifier.updateFlag('feature_creator_studio_enabled', false);
      await tester.pumpAndSettle();

      // Creator studio is strictly removed from view, spotlight remains
      expect(find.text('Creator Studio Button Active'), findsNothing);
      expect(find.text('Spotlight Hero Carousel Active'), findsOneWidget);

      // Live mutation: Turn spotlight OFF
      notifier.updateFlag('section_spotlight_enabled', false);
      await tester.pumpAndSettle();

      // Both now strictly unmounted
      expect(find.text('Creator Studio Button Active'), findsNothing);
      expect(find.text('Spotlight Hero Carousel Active'), findsNothing);
    });
  });

  group('Granular Vibe Search, Social & Feed Flag Tests', () {
    test('Multi-variant flag resolution for vibe_search, social, and feed', () {
      // 1. Both forms of vibe_search disabled
      final vibeOff1 = const FeatureFlagsState(flags: {'vibe_search_enabled': false});
      expect(vibeOff1.isVibeSearchEnabled, isFalse);

      final vibeOff2 = const FeatureFlagsState(flags: {'feature_vibe_search_enabled': false});
      expect(vibeOff2.isVibeSearchEnabled, isFalse);

      final vibeOn = const FeatureFlagsState(flags: {'vibe_search_enabled': true});
      expect(vibeOn.isVibeSearchEnabled, isTrue);

      // 2. Feed disabled
      final feedOff = const FeatureFlagsState(flags: {'page_feed_enabled': false});
      expect(feedOff.isFeedEnabled, isFalse);

      final feedOn = const FeatureFlagsState(flags: {'page_feed_enabled': true});
      expect(feedOn.isFeedEnabled, isTrue);

      // 3. Social disabled
      final socialOff = const FeatureFlagsState(flags: {'page_social_enabled': false});
      expect(socialOff.isSocialEnabled, isFalse);
      expect(socialOff.isCommunityPostsEnabled, isFalse);

      // 4. Community posts disabled independently
      final postsOff = const FeatureFlagsState(flags: {
        'page_social_enabled': true,
        'community_posts_enabled': false,
      });
      expect(postsOff.isSocialEnabled, isTrue);
      expect(postsOff.isCommunityPostsEnabled, isFalse);
    });

    testWidgets('Live UI Reaction: Vibe Search & Post authoring conditionally render based on flags', (tester) async {
      late MockFeatureFlagsNotifier notifier;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            featureFlagsProvider.overrideWith((ref) {
              notifier = MockFeatureFlagsNotifier({
                'vibe_search_enabled': true,
                'page_social_enabled': true,
                'community_posts_enabled': true,
                'page_feed_enabled': true,
              });
              return notifier;
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme(),
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final flags = ref.watch(featureFlagsProvider);
                  return Column(
                    children: [
                      if (flags.isVibeSearchEnabled)
                        const Text('Vibe Search Chip Active'),
                      if (flags.isFeedEnabled)
                        const Text('Feed Destination Active'),
                      if (flags.isSocialEnabled)
                        const Text('Social Destination Active'),
                      if (flags.isCommunityPostsEnabled)
                        const Text('Write Post Button Active'),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

      // Verify all are initially present
      expect(find.text('Vibe Search Chip Active'), findsOneWidget);
      expect(find.text('Feed Destination Active'), findsOneWidget);
      expect(find.text('Social Destination Active'), findsOneWidget);
      expect(find.text('Write Post Button Active'), findsOneWidget);

      // Turn OFF vibe_search_enabled
      notifier.updateFlag('vibe_search_enabled', false);
      await tester.pumpAndSettle();

      // Vibe search chip is removed from view
      expect(find.text('Vibe Search Chip Active'), findsNothing);
      expect(find.text('Feed Destination Active'), findsOneWidget);
      expect(find.text('Social Destination Active'), findsOneWidget);
      expect(find.text('Write Post Button Active'), findsOneWidget);

      // Turn OFF page_feed_enabled and page_social_enabled
      notifier.updateFlag('page_feed_enabled', false);
      notifier.updateFlag('page_social_enabled', false);
      await tester.pumpAndSettle();

      // Feed, Social, and Write Post are all strictly removed from view
      expect(find.text('Vibe Search Chip Active'), findsNothing);
      expect(find.text('Feed Destination Active'), findsNothing);
      expect(find.text('Social Destination Active'), findsNothing);
      expect(find.text('Write Post Button Active'), findsNothing);
    });
  });
}
