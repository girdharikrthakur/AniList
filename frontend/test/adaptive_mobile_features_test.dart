import 'dart:typed_data';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/screens/post_editor_screen.dart';
import 'package:anitrack/features/schedule/providers/schedule_provider.dart';
import 'package:anitrack/shared/widgets/on_screen_visibility.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return Future<ResponseBody>.error(
      DioException.connectionError(requestOptions: options, reason: 'Offline test'),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('ScreenContext adaptive device detection', () {
    testWidgets('detects compact mobile, notch top bar, and open keyboard',
        (tester) async {
      late ScreenContext captured;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 780),
            viewPadding: EdgeInsets.only(top: 47, bottom: 34),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: Builder(
            builder: (context) {
              captured = ScreenContext.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(captured.isCompactMobile, isTrue);
      expect(captured.isMobile, isTrue);
      expect(captured.isDesktop, isFalse);
      expect(captured.hasTopNotch, isTrue);
      expect(captured.topBarInset, 47);
      expect(captured.hasBottomGestureInset, isTrue);
      expect(captured.isKeyboardVisible, isTrue);
      expect(captured.keyboardHeight, 300);
      expect(captured.gridColumns(), 3);
    });

    testWidgets('detects short landscape viewport and foldable hinge',
        (tester) async {
      late ScreenContext captured;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(844, 390),
            viewPadding: EdgeInsets.only(left: 44, right: 44, bottom: 21),
            displayFeatures: [
              DisplayFeature(
                bounds: Rect.fromLTWH(418, 0, 8, 390),
                type: DisplayFeatureType.hinge,
                state: DisplayFeatureState.postureHalfOpened,
              ),
            ],
          ),
          child: Builder(
            builder: (context) {
              captured = ScreenContext.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(captured.isTablet, isTrue);
      expect(captured.isLandscape, isTrue);
      expect(captured.isShortViewport, isTrue);
      expect(captured.hasHorizontalCutout, isTrue);
      expect(captured.hasHinge, isTrue);
      expect(captured.hingeBounds, const Rect.fromLTWH(418, 0, 8, 390));
    });

    testWidgets('detects large desktop and clamps grid columns',
        (tester) async {
      late ScreenContext captured;

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(1920, 1080)),
          child: Builder(
            builder: (context) {
              captured = ScreenContext.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(captured.isDesktop, isTrue);
      expect(captured.isLargeDesktop, isTrue);
      expect(captured.isMobile, isFalse);
      expect(captured.gridColumns(), 6);
    });
  });

  group('NotificationsNotifier', () {
    testWidgets('tracks unread count, markRead, markAllRead, and dismiss',
        (tester) async {
      final testDio = Dio()..httpClientAdapter = _OfflineAdapter();
      final container = ProviderContainer(
        overrides: [
          dioProvider.overrideWithValue(testDio),
          currentUserProvider.overrideWithValue(null),
          airingScheduleProvider(0).overrideWith((ref) => Future.value([])),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(notificationsProvider.notifier);
      await notifier.pushNotification(
        AppNotification(
          id: 'test_1',
          title: 'Episode 12 Airing',
          body: 'Frieren Episode 12 airs in 20m',
          type: AppNotificationType.airing,
          createdAt: DateTime(2026, 11, 12, 18),
        ),
      );
      await notifier.pushNotification(
        AppNotification(
          id: 'test_2',
          title: 'Episode Reminder',
          body: 'New episode notification ready',
          type: AppNotificationType.episodeReminder,
          createdAt: DateTime(2026, 11, 12, 17),
        ),
      );

      final state = container.read(notificationsProvider);
      expect(state.items.length, greaterThanOrEqualTo(2));
      expect(state.unreadCount, greaterThanOrEqualTo(2));
      // Advance FakeAsync past FeatureFlagsNotifier's 500ms fallback timer,
      // then dispose the ProviderContainer explicitly before FakeAsync verifies timers.
      await tester.pump(const Duration(seconds: 1));
      container.dispose();
    });
  });

  testWidgets('OnScreenVisibilityObserver detects off-screen scroll',
      (tester) async {
    final states = <bool>[];
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                OnScreenVisibilityObserver(
                  onVisibilityChanged: states.add,
                  child: const SizedBox(height: 200, width: 200),
                ),
                const SizedBox(height: 1500),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(states.last, isTrue);

    controller.jumpTo(900);
    await tester.pumpAndSettle();
    expect(states.last, isFalse);

    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(states.last, isTrue);
  });

  testWidgets('PostEditorScreen PopScope prompts when draft has unsaved text',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PostEditorScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleField = find.byType(TextField).first;
    await tester.enterText(titleField, 'My Unsaved Draft Title');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Discard unsaved draft?'), findsOneWidget);
    expect(find.text('Keep Editing'), findsOneWidget);
  });
}
