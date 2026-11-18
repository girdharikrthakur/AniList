import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/shared/design_system/ani_toast.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';

void main() {
  testWidgets('InAppNotification displays dynamic pill with title and message',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                InAppNotification.show(
                  context,
                  title: 'Update Available',
                  message: 'A new release is ready',
                  type: InAppNotificationType.info,
                );
              },
              child: const Text('Show Notification'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show Notification'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Update Available'), findsOneWidget);
    expect(find.text('A new release is ready'), findsOneWidget);
  });

  testWidgets(
      'InAppNotification.refreshing renders progress spinner and default Refreshing text',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                InAppNotification.refreshing(context);
              },
              child: const Text('Trigger Refresh'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger Refresh'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Refreshing...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('InAppNotification supports custom action button and callback',
      (tester) async {
    bool actionFired = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                InAppNotification.success(
                  context,
                  'Item saved',
                  actionLabel: 'Undo',
                  onAction: () => actionFired = true,
                );
              },
              child: const Text('Save Item'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Save Item'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Item saved'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(actionFired, isTrue);
  });

  testWidgets('AniToast backwards compatibility layer routes to dynamic pill',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                AniToast.warning(context, 'Battery low warning');
              },
              child: const Text('Trigger Warning'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger Warning'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Battery low warning'), findsOneWidget);
  });
}
