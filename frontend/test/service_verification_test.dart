import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/service_verification_panel.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/screens/login_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';

class _Test2faAuthNotifier extends AuthStateNotifier {
  String smsResultStatus = 'failed';

  _Test2faAuthNotifier()
      : super(
          Dio(),
          TokenStorage(const FlutterSecureStorage()),
          DataCacheService(),
        ) {
    state = const Unauthenticated();
  }

  @override
  Future<void> checkAuthStatus() async {}

  @override
  Future<LoginAttemptResult> loginWithChallenge(
    String email,
    String password,
  ) async {
    return const LoginAttemptResult(
      ok: false,
      challenge: TwoFactorChallenge(
        mfaToken: 'mfa-sms-token',
        allowedMethods: ['sms', 'email', 'totp'],
        primaryMethod: 'sms',
        maskedPhone: '******4567',
        maskedEmail: 't***@example.com',
      ),
    );
  }

  @override
  Future<
      ({
        bool ok,
        String? message,
        String? error,
        String? deliveryStatus,
        String? deliveryProvider,
      })> sendTwoFactorOtp({
    required String mfaToken,
    required String factor,
  }) async {
    if (factor == 'sms' && smsResultStatus == 'failed') {
      return (
        ok: false,
        message: null,
        error: 'SMS gateway is unavailable',
        deliveryStatus: 'failed',
        deliveryProvider: 'twilio',
      );
    }
    return (
      ok: true,
      message: 'Verification code simulated in dev console.',
      error: null,
      deliveryStatus: 'simulated',
      deliveryProvider: 'console_dev',
    );
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Login 2FA dialog notifies user when SMS delivery fails or runs in simulation mode',
      (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final authNotifier = _Test2faAuthNotifier();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => authNotifier),
          authProvidersCapabilitiesProvider.overrideWith(
            (_) async => const AuthProvidersCapabilities(
              google: AuthProviderCapability(
                enabled: true,
                configured: true,
                healthState: 'healthy',
              ),
              smsOtp: AuthProviderCapability(
                enabled: true,
                configured: false,
                healthState: 'failing',
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LoginScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Google OAuth button appears when enabled in capabilities
    expect(find.text('Google'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'test@example.com');
    await tester.enterText(fields.at(1), 'Password123!');
    final signInBtn = find.descendant(
      of: find.byType(LoginScreen),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'AniButton',
      ),
    ).first;
    await tester.ensureVisible(signInBtn);
    await tester.tap(signInBtn);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.text('Two-Factor Verification'), findsOneWidget);
    expect(find.text('Send Code'), findsOneWidget);

    // 1. Trigger failing SMS delivery -> inline error + notification toast
    await tester.tap(find.text('Send Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('SMS gateway is unavailable'), findsOneWidget);
    expect(find.textContaining('SMS send failed'), findsOneWidget);

    // Clear active toast timers before ending test
    InAppNotification.dismiss();
    await tester.pump(const Duration(milliseconds: 250));
  });

  testWidgets('ServiceVerificationPanel renders service health cards and delivery log entries cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const adminUser = UserModel(
      id: 1,
      email: 'admin@anitrack.local',
      username: 'SuperAdmin',
      role: 'super_admin',
      isVerified: true,
    );

    const fakeOverview = ServiceVerificationOverviewModel(
      windowHours: 24,
      totalEvents24h: 14,
      totalFailures24h: 2,
      healthyServices: 1,
      runningServices: 1,
      unconfiguredServices: 1,
      failingServices: 1,
      totalServices: 3,
      services: [
        ServiceHealthSummaryModel(
          serviceType: 'email_smtp',
          label: 'Email OTP / SMTP',
          category: 'auth',
          channel: 'email',
          provider: 'smtp',
          enabled: true,
          configured: true,
          running: true,
          healthState: 'healthy',
          statusReason: 'Running: SMTP relay active.',
          total24h: 10,
          succeeded24h: 10,
          simulated24h: 0,
          failed24h: 0,
          successRate: 100.0,
          avgLatencyMs: 210,
        ),
        ServiceHealthSummaryModel(
          serviceType: 'sms_gateway',
          label: 'SMS OTP Gateway',
          category: 'auth',
          channel: 'sms',
          provider: 'twilio',
          enabled: true,
          configured: true,
          running: false,
          healthState: 'failing',
          statusReason: 'Error: Twilio HTTP 400: Unverified destination',
          total24h: 4,
          succeeded24h: 2,
          simulated24h: 0,
          failed24h: 2,
          successRate: 50.0,
          avgLatencyMs: 420,
          lastError: 'Twilio HTTP 400: Unverified destination',
        ),
        ServiceHealthSummaryModel(
          serviceType: 'redis_cache',
          label: 'Distributed Redis Cache',
          category: 'infrastructure',
          channel: 'cache',
          provider: 'memory_fallback',
          enabled: true,
          configured: false,
          running: false,
          healthState: 'unconfigured',
          statusReason: 'Not configured: Redis connection URL is empty.',
          missingConfig: ['redis_url'],
          total24h: 0,
          succeeded24h: 0,
          simulated24h: 0,
          failed24h: 0,
          successRate: 0.0,
        ),
      ],
    );

    const fakeLogs = ServiceDeliveryLogPageModel(
      items: [
        ServiceDeliveryLogModel(
          id: 1,
          serviceType: 'sms_gateway',
          operation: 'mfa_sms_otp',
          provider: 'twilio',
          status: 'failed',
          targetMasked: '******4567',
          latencyMs: 420,
          errorCode: 'TWILIO_HTTP_400',
          errorDetail: 'Unverified destination',
          createdAt: '2026-11-29T19:00:00',
        ),
      ],
      total: 1,
      page: 1,
      totalPages: 1,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serviceVerificationOverviewProvider.overrideWith((_) async => fakeOverview),
          serviceDeliveryLogsProvider.overrideWith((_, _) async => fakeLogs),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: ServiceVerificationPanel(currentUser: adminUser),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Services Status & Diagnostics'), findsOneWidget);
    expect(find.text('Email OTP / SMTP'), findsOneWidget);
    expect(find.text('SMS OTP Gateway'), findsOneWidget);
    expect(find.text('Distributed Redis Cache'), findsOneWidget);
    expect(find.text('RUNNING · HEALTHY'), findsOneWidget);
    expect(find.text('FAILING'), findsOneWidget);
    expect(find.text('UNCONFIGURED'), findsOneWidget);
    expect(find.textContaining('Why: Not configured: Redis connection URL is empty.'), findsOneWidget);
    expect(find.text('Missing config: redis_url'), findsOneWidget);
    expect(find.text('sms_gateway · mfa_sms_otp'), findsOneWidget);
    expect(find.textContaining('Unverified destination'), findsWidgets);

    // Toggle "Issues Only" -> hides running healthy Email OTP card, keeps failing/unconfigured ones
    await tester.tap(find.text('Issues Only'));
    await tester.pump();
    expect(find.text('Email OTP / SMTP'), findsNothing);
    expect(find.text('SMS OTP Gateway'), findsOneWidget);
    expect(find.text('Distributed Redis Cache'), findsOneWidget);
  });
}
