import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:anitrack/core/providers/activity_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/shared/widgets/activity_center_sheet.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('ActivityNotifier & Selectors', () {
    test('tracks running tasks, updates, completion, and error states', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(activityProvider.notifier);
      expect(container.read(hasActiveTasksProvider), isFalse);
      expect(container.read(activeTasksProvider), isEmpty);
      expect(container.read(latestActiveTaskProvider), isNull);

      // Start task
      notifier.startTask(
        'data_sync',
        title: 'Cloud Data Sync',
        description: 'Checking server timestamps...',
      );

      expect(container.read(hasActiveTasksProvider), isTrue);
      expect(container.read(activeTasksProvider).length, equals(1));
      expect(container.read(latestActiveTaskProvider)?.id, equals('data_sync'));
      expect(container.read(latestActiveTaskProvider)?.isRunning, isTrue);

      // Update task
      notifier.updateTask(
        'data_sync',
        description: 'Synchronizing catalog...',
      );
      expect(
        container.read(latestActiveTaskProvider)?.description,
        equals('Synchronizing catalog...'),
      );

      // Complete task
      notifier.completeTask(
        'data_sync',
        description: 'Cloud data up to date',
      );
      expect(container.read(hasActiveTasksProvider), isFalse);
      expect(container.read(activeTasksProvider), isEmpty);
      expect(container.read(activityProvider).first.status, equals(ActivityStatus.completed));
      expect(container.read(activityProvider).first.completedAt, isNotNull);

      // Fail task
      notifier.startTask(
        'offline_reports',
        title: 'Offline Reports',
        description: 'Uploading reports...',
      );
      notifier.failTask(
        'offline_reports',
        error: 'Network timeout',
        description: 'Upload failed',
      );
      final tasks = container.read(activityProvider);
      expect(tasks.first.status, equals(ActivityStatus.error));
      expect(tasks.first.error, equals('Network timeout'));

      // Clear history
      notifier.clearHistory();
      expect(container.read(activityProvider), isEmpty);
    });
  });

  group('ActivityCenterSheet Widget', () {
    testWidgets('renders active tasks and recent operations cleanly', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(activityProvider.notifier);
      notifier.startTask(
        'data_sync',
        title: 'Cloud Data Sync',
        description: 'Checking server timestamps...',
      );
      notifier.startTask(
        'analytics_flush',
        title: 'Analytics Telemetry',
        description: 'Flushing event buffer...',
      );
      notifier.completeTask(
        'analytics_flush',
        description: 'Flushed 5 events',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ActivityCenterSheet(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Background Activity Center'), findsOneWidget);
      expect(find.text('Running Tasks'), findsOneWidget);
      expect(find.text('Cloud Data Sync'), findsOneWidget);
      expect(find.text('Checking server timestamps...'), findsOneWidget);
      expect(find.text('Recent Operations'), findsOneWidget);
      expect(find.text('Analytics Telemetry'), findsOneWidget);
      expect(find.text('Sync Cloud Now'), findsOneWidget);
      expect(find.text('Clear'), findsOneWidget);

      // Tap clear
      await tester.tap(find.text('Clear'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Recent completed tasks cleared; running task remains
      expect(find.text('Cloud Data Sync'), findsOneWidget);
      expect(find.text('Analytics Telemetry'), findsNothing);
    });
  });
}
