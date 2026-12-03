import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';

void main() {
  group('Phase 1 AniList OAuth2 parsing & models', () {
    test('parseAniListCallbackInput extracts code and state from custom URI', () {
      final res = AuthStateNotifier.parseAniListCallbackInput(
        'anitrack://oauth/anilist/callback?code=auth_code_123&state=signed_state_abc',
        fallbackState: 'fallback',
      );
      expect(res.code, 'auth_code_123');
      expect(res.state, 'signed_state_abc');
    });

    test('parseAniListCallbackInput supports raw authorization code with fallback state', () {
      final res = AuthStateNotifier.parseAniListCallbackInput(
        '  raw_code_999  ',
        fallbackState: 'csrf_state_999',
      );
      expect(res.code, 'raw_code_999');
      expect(res.state, 'csrf_state_999');
    });

    test('AuthProvidersCapabilities and AniListLinkStatus parse JSON cleanly', () {
      final caps = AuthProvidersCapabilities.fromJson({
        'email_otp': {'enabled': true, 'configured': true, 'health_state': 'healthy'},
        'anilist': {'enabled': true, 'configured': true, 'health_state': 'healthy'},
      });
      expect(caps.anilist.enabled, isTrue);
      expect(caps.anilist.configured, isTrue);
      expect(caps.anilist.isUsable, isTrue);

      final link = AniListLinkStatus.fromJson({
        'linked': true,
        'anilist_user_id': 12345,
        'anilist_username': 'KiritoDev',
        'is_expired': false,
      });
      expect(link.linked, isTrue);
      expect(link.anilistUserId, 12345);
      expect(link.anilistUsername, 'KiritoDev');
      expect(link.isExpired, isFalse);
    });
  });
}
