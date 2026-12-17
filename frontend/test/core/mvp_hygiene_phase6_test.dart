import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';

void main() {
  group('Phase 6 MVP Scope Gating', () {
    test('mvp_mode hides non-MVP pages & modules while preserving core MVP routes', () {
      const mvpFlags = FeatureFlagsState(flags: {'mvp_mode': true});

      expect(mvpFlags.isMvpMode, isTrue);

      // Core MVP routes & modules stay enabled
      expect(mvpFlags.isPageEnabled('schedule'), isTrue);
      expect(mvpFlags.isFeatureEnabled('manga_bridge'), isTrue);
      expect(mvpFlags.isFeatureEnabled('binge_planner'), isTrue);
      expect(mvpFlags.isFeatureEnabled('franchise_graph'), isTrue);
      expect(mvpFlags.isFeatureEnabled('calendar_sync'), isTrue);
      expect(mvpFlags.isNotificationsEnabled, isTrue);

      // Out-of-scope modules are gated off under MVP mode
      expect(mvpFlags.isFeedEnabled, isFalse);
      expect(mvpFlags.isSocialEnabled, isFalse);
      expect(mvpFlags.isPageEnabled('tournaments'), isFalse);
      expect(mvpFlags.isPageEnabled('tier_list'), isFalse);
      expect(mvpFlags.isPageEnabled('watch_party'), isFalse);
      expect(mvpFlags.isPageEnabled('compare'), isFalse);
      expect(mvpFlags.isFeatureEnabled('creator_studio'), isFalse);
      expect(mvpFlags.isFeatureEnabled('journey_receipt'), isFalse);
      expect(mvpFlags.isFeatureEnabled('seiyuu_graph'), isFalse);
      expect(mvpFlags.isFeatureEnabled('theme_vault'), isFalse);
    });
  });

  group('Anime Detail Section Feature Flags', () {
    const detailSectionKeys = [
      'trailer',
      'ratings',
      'audio_tracks',
      'specs',
      'alt_titles',
      'synopsis',
      'tags',
      'gallery',
      'streaming',
      'characters',
      'episode_guide',
      'staff',
      'recommendations',
      'social_links',
    ];

    test('all detail sections default to enabled when flags map is empty', () {
      const emptyFlags = FeatureFlagsState();
      for (final key in detailSectionKeys) {
        expect(
          emptyFlags.isDetailSectionEnabled(key),
          isTrue,
          reason: 'Expected $key to default to true',
        );
      }
      expect(emptyFlags.hasAnyDetailSidebarSection, isTrue);
    });

    test('isDetailSectionEnabled respects normalized and full flag keys', () {
      const flags = FeatureFlagsState(
        flags: {
          'detail_section_trailer_enabled': false,
          'detail_section_gallery_enabled': false,
          'detail_section_staff_enabled': false,
        },
      );

      expect(flags.isDetailSectionEnabled('trailer'), isFalse);
      expect(
        flags.isDetailSectionEnabled('detail_section_trailer_enabled'),
        isFalse,
      );
      expect(flags.isDetailSectionEnabled('gallery'), isFalse);
      expect(flags.isDetailSectionEnabled('staff'), isFalse);
      expect(flags.isDetailSectionEnabled('synopsis'), isTrue);
    });

    test('hasAnyDetailSidebarSection collapses when all sidebar sections are off', () {
      const hiddenSidebar = FeatureFlagsState(
        flags: {
          'detail_section_recommendations_enabled': false,
          'detail_section_social_links_enabled': false,
          'feature_detail_sidebar_ad_enabled': false,
        },
      );
      expect(hiddenSidebar.hasAnyDetailSidebarSection, isFalse);

      const recsOnly = FeatureFlagsState(
        flags: {
          'detail_section_recommendations_enabled': true,
          'detail_section_social_links_enabled': false,
          'feature_detail_sidebar_ad_enabled': false,
        },
      );
      expect(recsOnly.hasAnyDetailSidebarSection, isTrue);
    });
  });
}
