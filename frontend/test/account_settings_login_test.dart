import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/storage_provider.dart';
import 'package:anitrack/core/router/app_router.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/widgets/main_shell.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/screens/forgot_password_screen.dart';
import 'package:anitrack/features/auth/screens/login_screen.dart';
import 'package:anitrack/features/auth/screens/register_screen.dart';
import 'package:anitrack/features/auth/screens/verify_email_screen.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';
import 'package:anitrack/features/auth/widgets/auth_feedback_widgets.dart';
import 'package:anitrack/features/settings/models/setting_category.dart';
import 'package:anitrack/features/settings/screens/category_settings_screen.dart';
import 'package:anitrack/features/settings/widgets/desktop_settings_layout.dart';
import 'package:anitrack/features/profile/screens/profile_screen.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';

class _FakeAuthNotifier extends AuthStateNotifier {
  _FakeAuthNotifier()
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
  Future<
      ({
        bool ok,
        String? message,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
      })> requestPasswordReset(String email) async {
    return (
      ok: true,
      message: 'Code sent',
      error: null,
      cooldownSeconds: 15,
      deliveryStatus: 'sent',
      deliveryProvider: 'smtp',
    );
  }

  @override
  Future<
      ({
        bool ok,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
        String? message,
      })> sendEmailOtp() async {
    return (
      ok: true,
      error: null,
      cooldownSeconds: 20,
      deliveryStatus: 'sent',
      deliveryProvider: 'smtp',
      message: 'Verification code sent.',
    );
  }

  bool require2faOnLogin = false;
  bool requireEmailVerifyOnLogin = false;
  int loginCalls = 0;
  int unverifiedResendCalls = 0;
  String? lastVerifiedCode;
  String? lastVerifiedFactor;

  @override
  Future<LoginAttemptResult> loginWithChallenge(
    String email,
    String password,
  ) async {
    loginCalls++;
    if (requireEmailVerifyOnLogin) {
      const msg =
          'Email verification is required before logging in. Please verify your email.';
      state = const Unauthenticated(error: msg);
      return const LoginAttemptResult(
        ok: false,
        requiresEmailVerification: true,
        error: msg,
      );
    }
    if (require2faOnLogin) {
      state = const Unauthenticated();
      return const LoginAttemptResult(
        ok: false,
        challenge: TwoFactorChallenge(
          mfaToken: 'mfa-token-123',
          allowedMethods: ['totp', 'email'],
          primaryMethod: 'totp',
          maskedEmail: 't***@anitrack.local',
        ),
      );
    }
    state = const Authenticated(
      user: UserModel(
        id: 1,
        email: 'test@anitrack.local',
        username: 'TestOtaku',
        role: 'user',
        isVerified: true,
      ),
      accessToken: 'fake-token',
    );
    return const LoginAttemptResult(ok: true);
  }

  @override
  Future<({bool ok, String? error})> verifyTwoFactorLogin({
    required String mfaToken,
    required String factor,
    required String code,
    bool rememberDevice = false,
  }) async {
    lastVerifiedCode = code;
    lastVerifiedFactor = factor;
    state = const Authenticated(
      user: UserModel(
        id: 1,
        email: 'test@anitrack.local',
        username: 'TestOtaku',
        role: 'user',
        isVerified: true,
      ),
      accessToken: 'verified-token',
    );
    return (ok: true, error: null);
  }

  @override
  Future<
      ({
        bool ok,
        String? error,
        int? cooldownSeconds,
        String? deliveryStatus,
        String? deliveryProvider,
        String? message,
      })> resendUnverifiedEmailOtp({
    required String email,
    required String password,
  }) async {
    unverifiedResendCalls++;
    return (
      ok: true,
      error: null,
      cooldownSeconds: 60,
      deliveryStatus: 'sent',
      deliveryProvider: 'smtp',
      message: 'Code sent.',
    );
  }

  @override
  Future<LoginAttemptResult> verifyUnverifiedEmailOtp({
    required String email,
    required String password,
    required String code,
  }) async {
    lastVerifiedCode = code;
    state = const Authenticated(
      user: UserModel(
        id: 1,
        email: 'test@anitrack.local',
        username: 'TestOtaku',
        role: 'user',
        isVerified: true,
      ),
      accessToken: 'unverified-flow-token',
    );
    return const LoginAttemptResult(ok: true);
  }

  void setAuthenticated(UserModel user) {
    state = const AuthLoading();
    state = Authenticated(user: user, accessToken: 'fake-token');
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('acct_test_hive_');
    Hive.init(tempDir.path);
    await Hive.openBox(AppConstants.settingsBoxName);
    await Hive.openBox(AppConstants.animeBoxName);
    await Hive.openBox(AppConstants.communityBoxName);
    await Hive.openBox(AppConstants.watchlistBoxName);
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('CategorySettingsScreen(account) renders cleanly for authenticated unverified user', (tester) async {
    const user = UserModel(
      id: 1,
      email: 'test@anitrack.local',
      username: 'TestOtaku',
      role: 'admin',
      isVerified: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
        ],
        child: const MaterialApp(
          home: CategorySettingsScreen(category: SettingCategory.account),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('TestOtaku'), findsOneWidget);
    expect(find.text('Verify Now'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);
  });

  testWidgets('ProfileScreen renders Settings cleanly for authenticated user', (tester) async {
    const user = UserModel(
      id: 1,
      email: 'test@anitrack.local',
      username: 'TestOtaku',
      role: 'admin',
      isVerified: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
        ],
        child: const MaterialApp(
          home: ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Account & Security'), findsOneWidget);
    expect(find.text('test@anitrack.local · Verified'), findsOneWidget);
  });

  testWidgets('Full GoRouter login transition does not throw rendering exception', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late _FakeAuthNotifier fakeNotifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) {
            fakeNotifier = _FakeAuthNotifier();
            return fakeNotifier;
          }),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            final router = ref.watch(appRouterProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final element = tester.element(find.byType(MaterialApp));
    final container = ProviderScope.containerOf(element);
    final router = container.read(appRouterProvider);

    router.go(AppRoutes.profile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    router.push('/settings/account');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CategorySettingsScreen), findsOneWidget);

    router.push(AppRoutes.login);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LoginScreen), findsOneWidget);

    fakeNotifier.setAuthenticated(
      const UserModel(
        id: 1,
        email: 'test@anitrack.local',
        username: 'TestOtaku',
        role: 'admin',
        isVerified: true,
      ),
    );
    final loginContext = tester.element(find.byType(LoginScreen));
    InAppNotification.success(loginContext, 'Signed in successfully');
    if (loginContext.canPop()) {
      loginContext.pop();
    } else {
      loginContext.go(AppRoutes.discover);
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Display Rendering Exception'), findsNothing);
    expect(find.byType(CategorySettingsScreen), findsOneWidget);

    for (final route in [
      AppRoutes.discover,
      AppRoutes.feed,
      AppRoutes.social,
      AppRoutes.search,
      AppRoutes.watchlist,
      AppRoutes.profile,
    ]) {
      router.go(route);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Display Rendering Exception'), findsNothing, reason: 'Failed on $route');
    }
  });

  testWidgets('Desktop Settings (>=900px) shows split-pane layout, inline theme switcher, and global search',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const user = UserModel(
      id: 1,
      email: 'test@anitrack.local',
      username: 'TestOtaku',
      role: 'admin',
      isVerified: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfileScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DesktopSettingsLayout), findsOneWidget);
    expect(find.byType(AniContentSwitcher), findsWidgets);
    expect(find.text('Theme Mode'), findsOneWidget);
    expect(find.text('Dark Mode'), findsWidgets);
    expect(find.text('Light Mode'), findsWidgets);
    expect(find.text('System Default'), findsWidgets);
    expect(find.text('Search all settings...'), findsOneWidget);

    // Switch sidebar category to Account & Security
    await tester.tap(find.byKey(const Key('desktop_settings_nav_account')));
    await tester.pumpAndSettle();
    expect(find.text('TestOtaku'), findsOneWidget);

    // Search all settings and jump to Streaming & Playback
    await tester.enterText(find.byType(TextField), 'crunchyroll');
    await tester.pumpAndSettle();
    expect(find.text('Preferred Streaming Provider & Trailers'), findsOneWidget);
    await tester.tap(find.text('Preferred Streaming Provider & Trailers'));
    await tester.pumpAndSettle();
    expect(find.text('Preferred Streaming Provider'), findsOneWidget);
  });

  testWidgets(
      'Authenticated user closing ForgotPasswordScreen returns to Settings cleanly without showing LoginScreen',
      (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) {
            final n = _FakeAuthNotifier();
            n.setAuthenticated(
              const UserModel(
                id: 7,
                email: 'signedin@anitrack.local',
                username: 'SignedInOtaku',
                role: 'user',
                isVerified: true,
              ),
            );
            return n;
          }),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            final router = ref.watch(appRouterProvider);
            return MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final element = tester.element(find.byType(MaterialApp));
    final router = ProviderScope.containerOf(element).read(appRouterProvider);

    router.go(AppRoutes.profile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    router.push('/settings/account');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CategorySettingsScreen), findsOneWidget);

    // Open Change/Reset Password dialog and switch to Email OTP reset
    final resetTile = find.text('Change or Reset Password');
    await tester.ensureVisible(resetTile);
    await tester.tap(resetTile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Update Password'), findsOneWidget);

    await tester.tap(find.text('Reset via Email OTP instead'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    // Signed-in email should be prefilled and LoginScreen must NOT appear on close
    expect(find.text('signedin@anitrack.local'), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.arrow_back).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(LoginScreen), findsNothing);
    expect(find.byType(CategorySettingsScreen), findsOneWidget);

    // Navigating directly to /auth/login while logged in should redirect away
    router.go(AppRoutes.login);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets(
      'OTP flows enforce minimum 60s cooldown and show post-send options only after first OTP is sent',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => _FakeAuthNotifier()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ForgotPasswordScreen(initialEmail: 'otaku@anitrack.local'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Before first send: only Send Reset Code is shown; no Enter OTP or Resend option yet.
    expect(find.text('Send Reset Code'), findsOneWidget);
    expect(find.text('Enter 6-Digit Reset OTP'), findsNothing);
    expect(find.textContaining('Resend in'), findsNothing);

    await tester.tap(find.text('Send Reset Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // After first send: switches to Reset form with minimum 60s resend wait.
    expect(find.text('Resend in 60s'), findsOneWidget);

    // Switching back to email step reveals Enter 6-Digit Reset OTP and active countdown.
    await tester.ensureVisible(find.text('Change Email'));
    await tester.tap(find.text('Change Email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter 6-Digit Reset OTP'), findsOneWidget);
    expect(find.text('Wait 60s'), findsOneWidget);

    // Also test VerifyEmailScreen without autoSendOnOpen
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => _FakeAuthNotifier()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: VerifyEmailScreen(autoSendOnOpen: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Send Verification Code'), findsOneWidget);
    expect(find.textContaining('Resend in'), findsNothing);

    await tester.tap(find.text('Send Verification Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Resend in 60s'), findsOneWidget);
  });

  testWidgets(
      'Unauthenticated /auth/verify-email redirects to /auth/login and LoginScreen supports interactive 2FA verification',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeAuth = _FakeAuthNotifier()..require2faOnLogin = true;

    late GoRouter router;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => fakeAuth),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            router = ref.watch(appRouterProvider);
            return MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Unauthenticated access to /auth/verify-email must redirect away from VerifyEmailScreen
    router.go(AppRoutes.verifyEmail);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(VerifyEmailScreen), findsNothing);

    // Fill login form and trigger 2FA dialog
    final fields = find.descendant(
      of: find.byType(LoginScreen),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'test@anitrack.local');
    await tester.enterText(fields.at(1), 'Password123!');
    final signInFinder = find.descendant(
      of: find.byType(LoginScreen),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'AniButton',
      ),
    ).first;
    await tester.ensureVisible(signInFinder);
    await tester.tap(signInFinder);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(fakeAuth.loginCalls, 1);
    expect(find.text('Two-Factor Verification'), findsOneWidget);
    expect(find.text('Verify & Sign In'), findsOneWidget);

    // Enter OTP and verify
    await tester.enterText(find.byType(TextField).last, '123456');
    final verifyBtn = find.text('Verify & Sign In');
    await tester.ensureVisible(verifyBtn);
    await tester.tap(verifyBtn);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(fakeAuth.lastVerifiedCode, '123456');
    expect(fakeAuth.lastVerifiedFactor, 'totp');
    expect(find.byType(LoginScreen), findsNothing);
    expect(find.text('Two-Factor Verification'), findsNothing);
  });

  test('AppErrorFormatter extracts Pydantic 422 validation lists and AuthValidators enforce rules', () {
    final msg = AppErrorFormatter.extractDetailMessage({
      'detail': [
        {'msg': 'Value error, Password cannot start or end with spaces'}
      ],
    });
    expect(msg, 'Password cannot start or end with spaces');

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(AuthValidators.validatePassword(' Valid123!', l10n), isNotNull);
    expect(AuthValidators.validatePassword('AllLettersNoNum', l10n), isNotNull);
    expect(AuthValidators.validatePassword('ValidPass1!', l10n), isNull);
    expect(AuthValidators.validateUsername('bad user', l10n), isNotNull);
    expect(AuthValidators.validateUsername('good_user-1.0', l10n), isNull);
    expect(AuthValidators.validateOtpCode('12345', l10n.authSixDigitResetCode), isNotNull);
    expect(AuthValidators.validateOtpCode('123456', l10n.authSixDigitResetCode), isNull);
  });

  testWidgets('VerifyEmailScreen(initialSent: true) starts 60s cooldown immediately', (tester) async {
    final fakeAuth = _FakeAuthNotifier();
    fakeAuth.setAuthenticated(
      const UserModel(
        id: 1,
        email: 'test@anitrack.local',
        username: 'TestOtaku',
        role: 'user',
        isVerified: false,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => fakeAuth),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: VerifyEmailScreen(initialSent: true),
        ),
      ),
    );
    await tester.pump();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.textContaining('60s'), findsOneWidget);
    expect(find.text(l10n.authVerifyLater), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('LoginScreen offers pre-login email verification dialog when verification is required', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeAuth = _FakeAuthNotifier()..requireEmailVerifyOnLogin = true;
    late GoRouter router;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => fakeAuth),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            router = ref.watch(appRouterProvider);
            return MaterialApp.router(
              routerConfig: router,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    router.go(AppRoutes.login);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final fields = find.descendant(
      of: find.byType(LoginScreen),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'test@anitrack.local');
    await tester.enterText(fields.at(1), 'Password123!');

    final signInFinder = find.descendant(
      of: find.byType(LoginScreen),
      matching: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'AniButton',
      ),
    ).first;
    await tester.ensureVisible(signInFinder);
    await tester.tap(signInFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Verify Email'), findsOneWidget);
    await tester.tap(find.text('Verify Email'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Verify & Sign In'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '654321');
    await tester.tap(find.text('Verify & Sign In'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(fakeAuth.lastVerifiedCode, '654321');
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('PasswordRequirementsChecklist and AuthWarningBanner indicate rules and warnings live', (tester) async {
    final pwController = TextEditingController();
    final confirmController = TextEditingController();
    addTearDown(pwController.dispose);
    addTearDown(confirmController.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const AuthWarningBanner(
                message: 'Resetting your password signs out all sessions.',
                tone: AuthBannerTone.warning,
              ),
              PasswordRequirementsChecklist(
                controller: pwController,
                confirmController: confirmController,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Resetting your password signs out all sessions.'), findsOneWidget);
    expect(find.text('8-128 characters'), findsOneWidget);
    expect(find.text('At least one number or special character'), findsOneWidget);
    expect(find.text('No leading or trailing spaces'), findsOneWidget);

    // Leading space triggers amber warning icon
    pwController.text = ' Valid123!';
    confirmController.text = 'Mismatch1!';
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(find.byIcon(Symbols.warning), findsWidgets);

    // Valid matching password clears warnings
    pwController.text = 'Valid123!';
    confirmController.text = 'Valid123!';
    await tester.pump();

    expect(find.text('Passwords do not match'), findsNothing);
    expect(find.byIcon(Symbols.check_circle), findsNWidgets(3));
  });

  testWidgets('RegisterScreen renders field rule tooltips and live password checklist', (tester) async {
    final fakeAuth = _FakeAuthNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => fakeAuth),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RegisterScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(FieldRuleTooltipIcon), findsNWidgets(3));
    expect(find.byType(PasswordRequirementsChecklist), findsOneWidget);
    expect(find.byTooltip(AuthValidators.usernameRuleHint), findsOneWidget);
    expect(find.byTooltip(AuthValidators.passwordRuleHint), findsOneWidget);
  });

  testWidgets('ForgotPasswordScreen shows session sign-out warning and checklist after code request', (tester) async {
    final fakeAuth = _FakeAuthNotifier();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => fakeAuth),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ForgotPasswordScreen(initialEmail: 'test@anitrack.local'),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.textContaining('Reset codes expire after 10 minutes'),
      findsOneWidget,
    );

    final sendButton = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'AniButton',
    ).first;
    await tester.ensureVisible(sendButton);
    await tester.tap(sendButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      find.textContaining('Resetting your password will immediately sign out all active sessions'),
      findsOneWidget,
    );
    expect(find.byType(PasswordRequirementsChecklist), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Admin user sees Admin Dashboard in Account Settings and Desktop Sidebar while standard user does not', (tester) async {
    tester.view.physicalSize = const Size(1366, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const superAdmin = UserModel(
      id: 1,
      email: 'admin@anitrack.local',
      username: 'admin',
      role: 'SUPER_ADMIN',
      isVerified: true,
    );
    const regularUser = UserModel(
      id: 2,
      email: 'otaku@anitrack.local',
      username: 'otaku',
      role: 'user',
      isVerified: true,
    );

    expect(superAdmin.isAdmin, isTrue);
    expect(superAdmin.isSuperAdmin, isTrue);
    expect(regularUser.isAdmin, isFalse);

    final l10n = lookupAppLocalizations(const Locale('en'));

    // 1. Account & Security exposes Admin Dashboard button for admin
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(superAdmin),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CategorySettingsScreen(category: SettingCategory.account),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.systemAdminDashboard), findsOneWidget);
    expect(find.text('Open Dashboard'), findsOneWidget);

    // 2. Desktop MainShell sidebar displays Admin Dashboard tab for admin
    final shellNavKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(superAdmin),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MainShell(
            currentPath: AppRoutes.profile,
            shellNavigatorKey: shellNavKey,
            shellChild: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(l10n.systemAdminDashboard), findsOneWidget);

    // 3. Regular user does not see Admin Dashboard in sidebar
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(regularUser),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MainShell(
            currentPath: AppRoutes.profile,
            shellNavigatorKey: shellNavKey,
            shellChild: const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text(l10n.systemAdminDashboard), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
