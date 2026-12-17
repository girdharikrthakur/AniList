import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/settings/widgets/local_backend_section.dart';

void main() {
  tearDown(() {
    AppConstants.setCustomBackendOrigin(null);
  });

  group('AppConstants runtime backend origin', () {
    test('normalizeOriginInput accepts valid HTTP/HTTPS origins and strips /api/v1', () {
      expect(
        AppConstants.normalizeOriginInput('http://192.168.1.42:8000'),
        'http://192.168.1.42:8000',
      );
      expect(
        AppConstants.normalizeOriginInput('  https://lan-server.local:8443/api/v1/ '),
        'https://lan-server.local:8443',
      );
      expect(
        AppConstants.normalizeOriginInput('http://10.0.2.2:9001/'),
        'http://10.0.2.2:9001',
      );
    });

    test('normalizeOriginInput rejects invalid schemes, empty host, and out-of-range ports', () {
      expect(AppConstants.normalizeOriginInput(''), isNull);
      expect(AppConstants.normalizeOriginInput('ftp://192.168.1.1:8000'), isNull);
      expect(AppConstants.normalizeOriginInput('http://:8000'), isNull);
      expect(AppConstants.normalizeOriginInput('192.168.1.1:8000'), isNull);
    });

    test('setCustomBackendOrigin updates effectiveApiBaseUrl and effectiveWsBaseUrl', () {
      expect(AppConstants.effectiveApiBaseUrl, AppConstants.apiBaseUrl);
      expect(AppConstants.effectiveWsBaseUrl, AppConstants.wsBaseUrl);

      AppConstants.setCustomBackendOrigin('http://192.168.1.50:8080');
      expect(AppConstants.effectiveOrigin, 'http://192.168.1.50:8080');
      expect(AppConstants.effectiveApiBaseUrl, 'http://192.168.1.50:8080/api/v1');
      expect(AppConstants.effectiveWsBaseUrl, 'ws://192.168.1.50:8080');

      AppConstants.setCustomBackendOrigin('https://mybox.local:8443');
      expect(AppConstants.effectiveWsBaseUrl, 'wss://mybox.local:8443');

      AppConstants.setCustomBackendOrigin(null);
      expect(AppConstants.effectiveApiBaseUrl, AppConstants.apiBaseUrl);
      expect(AppConstants.effectiveWsBaseUrl, AppConstants.wsBaseUrl);
    });

    test('resolveDefaultOrigin and resolveDefaultWsOrigin bind Web loopback defaults to active LAN host', () {
      final lanUri = Uri.parse('http://192.168.1.3:8080/#/discover');
      expect(
        AppConstants.resolveDefaultOrigin(
          isWeb: true,
          browserUriOverride: lanUri,
          configuredApiBaseUrl: 'http://127.0.0.1:8001/api/v1',
        ),
        'http://192.168.1.3:8001',
      );
      expect(
        AppConstants.resolveDefaultWsOrigin(
          isWeb: true,
          browserUriOverride: lanUri,
          configuredApiBaseUrl: 'http://127.0.0.1:8001/api/v1',
          configuredWsBaseUrl: 'ws://127.0.0.1:8001',
        ),
        'ws://192.168.1.3:8001',
      );
      // Explicit non-loopback backend URL is never overwritten
      expect(
        AppConstants.resolveDefaultOrigin(
          isWeb: true,
          browserUriOverride: lanUri,
          configuredApiBaseUrl: 'https://api.anitrack.example/api/v1',
        ),
        'https://api.anitrack.example',
      );
      // Public web host does not rewrite loopback defaults to arbitrary remote port 8000
      expect(
        AppConstants.resolveDefaultOrigin(
          isWeb: true,
          browserUriOverride: Uri.parse('https://anitrack.example/#/discover'),
          configuredApiBaseUrl: 'http://127.0.0.1:8000/api/v1',
        ),
        'http://127.0.0.1:8000',
      );
    });
  });

  group('BackendEndpointNotifier', () {
    test('setCustomOrigin updates state and resetToDefault restores default', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(backendEndpointProvider).isCustom, isFalse);

      final ok = await container
          .read(backendEndpointProvider.notifier)
          .setCustomOrigin('http://192.168.0.105:8010');
      expect(ok, isTrue);

      final updated = container.read(backendEndpointProvider);
      expect(updated.isCustom, isTrue);
      expect(updated.apiBaseUrl, 'http://192.168.0.105:8010/api/v1');
      expect(updated.wsBaseUrl, 'ws://192.168.0.105:8010');

      await container.read(backendEndpointProvider.notifier).resetToDefault();
      final reset = container.read(backendEndpointProvider);
      expect(reset.isCustom, isFalse);
      expect(reset.apiBaseUrl, AppConstants.apiBaseUrl);
    });
  });

  group('LocalBackendConfigCard widget', () {
    testWidgets('hides Android Emulator preset on desktop hosts', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: LocalBackendConfigCard(),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Local Network Backend'), findsOneWidget);
        expect(find.text('DEFAULT'), findsOneWidget);
        expect(find.text('Localhost (127.0.0.1:8000)'), findsOneWidget);
        expect(find.text('Android Emulator (10.0.2.2:8000)'), findsNothing);
        expect(find.text('Test Connection'), findsOneWidget);
        expect(find.text('Save & Apply'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('shows Android Emulator preset on Android and updates pending URL', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: LocalBackendConfigCard(),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('Android Emulator (10.0.2.2:8000)'), findsOneWidget);
        await tester.tap(find.text('Android Emulator (10.0.2.2:8000)'));
        await tester.pumpAndSettle();

        expect(
          find.text('Pending: http://10.0.2.2:8000/api/v1'),
          findsOneWidget,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
