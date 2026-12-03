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
}
