import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/system_hardware_info.dart';
import 'package:anitrack/features/reports/providers/report_provider.dart';
import 'package:anitrack/features/reports/widgets/report_issue_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('BreadcrumbTracker records and retrieves sanitized events', () {
    BreadcrumbTracker.clear();
    BreadcrumbTracker.recordNavigation('/home');
    BreadcrumbTracker.recordError('DioException: token=SECRET123 failed 404');
    final crumbs = BreadcrumbTracker.getRecent();

    expect(crumbs.length, equals(2));
    expect(crumbs.first['type'], equals('nav'));
    expect(crumbs.first['msg'], equals('/home'));
    expect(crumbs.last['type'], equals('error'));
    expect(crumbs.last['msg'], contains('token=REDACTED'));
  });

  test('SystemHardwareMetrics toMap formats hardware and memory correctly', () {
    const metrics = SystemHardwareMetrics(
      deviceModel: 'Samsung Galaxy S24 Ultra',
      manufacturer: 'Samsung',
      brand: 'samsung',
      sdkInt: 34,
      isPhysicalDevice: true,
      totalRamGB: '12.0 GB',
      freeRamGB: '5.4 GB',
      totalStorageGB: '256.0 GB',
      freeStorageGB: '84.2 GB',
      cpuCores: 8,
      cpuArchitecture: 'androidArm64',
      physicalResolution: '1440x3120',
      viewportResolution: '412x892',
      devicePixelRatio: 3.5,
      refreshRateHz: 120.0,
      cutoutTopInset: 32.0,
      navBottomInset: 16.0,
      textScaleFactor: 1.0,
      imageCacheCurrentMB: 14.5,
      imageCacheMaxMB: 100.0,
    );

    final map = metrics.toMap();
    expect(map['device_model'], equals('Samsung Galaxy S24 Ultra'));
    expect(map['manufacturer'], equals('Samsung'));
    expect(map['android_sdk_int'], equals(34));
    expect(map['total_ram'], equals('12.0 GB'));
    expect(map['free_ram'], equals('5.4 GB'));
    expect(map['total_storage'], equals('256.0 GB'));
    expect(map['free_storage'], equals('84.2 GB'));
    expect(map['refresh_rate_hz'], equals(120.0));
  });

  test('ReportDiagnostics collects non-sensitive environment and hardware metadata', () {
    const diag = ReportDiagnostics(
      platform: 'android',
      appVersion: '0.1.0',
      osVersion: 'Android 14 (API 34)',
      deviceModel: 'Google Pixel 8',
      screenResolution: '1080x2400 (DPR: 2.75)',
      activeRoute: '/anime/101',
      extra: {'anime_title': 'Frieren'},
    );

    final map = diag.toMap();
    expect(map['platform'], equals('android'));
    expect(map['app_version'], equals('0.1.0'));
    expect(map['device_model'], equals('Google Pixel 8'));
    expect(map['active_route'], equals('/anime/101'));
    expect(map['anime_title'], equals('Frieren'));
  });

  testWidgets('ReportIssueDialog renders clean toggle and hides telemetry data from user', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(Dio()),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme(),
          home: const Scaffold(
            body: ReportIssueDialog(
              initialCategory: 'ui_ux',
              targetTitle: 'Frieren: Beyond Journey\'s End',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify Category Pills exist
    expect(find.text('UI / UX Glitch'), findsOneWidget);
    expect(find.text('Data Correction'), findsOneWidget);
    expect(find.text('Bug / Crash'), findsOneWidget);

    // Verify Target Title is linked
    expect(find.text('Linked to: Frieren: Beyond Journey\'s End'), findsOneWidget);

    // Verify Clean Diagnostic Switch is present
    expect(find.text('Include System Diagnostics'), findsOneWidget);

    // Strictly ensure NO raw telemetry or details button is visible to the user
    expect(find.text('Preview diagnostic data'), findsNothing);
    expect(find.text('Hide details'), findsNothing);

    // Verify Input Fields and Submit
    expect(find.byType(TextField), findsAtLeastNWidgets(2));
    expect(find.text('Submit Report'), findsOneWidget);
  });
}
