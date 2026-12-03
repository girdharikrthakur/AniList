import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/errors/app_error_handler.dart';
import 'package:anitrack/core/providers/activity_provider.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/providers/hive_provider.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/core/utils/system_hardware_info.dart';
import 'package:anitrack/features/reports/models/user_report_model.dart';

sealed class ReportSubmitState {
  const ReportSubmitState();
}

class ReportSubmitIdle extends ReportSubmitState {
  const ReportSubmitIdle();
}

class ReportSubmitting extends ReportSubmitState {
  const ReportSubmitting();
}

class ReportSubmitSuccess extends ReportSubmitState {
  final String ticketId;
  final bool isQueuedOffline;
  const ReportSubmitSuccess({required this.ticketId, this.isQueuedOffline = false});
}

class ReportSubmitFailure extends ReportSubmitState {
  final String message;
  const ReportSubmitFailure(this.message);
}

class ReportDiagnostics {
  final String platform;
  final String appVersion;
  final String osVersion;
  final String? deviceModel;
  final String screenResolution;
  final String? activeRoute;
  final SystemHardwareMetrics? hardware;
  final List<Map<String, dynamic>>? breadcrumbs;
  final Map<String, dynamic> extra;

  const ReportDiagnostics({
    required this.platform,
    required this.appVersion,
    required this.osVersion,
    this.deviceModel,
    required this.screenResolution,
    this.activeRoute,
    this.hardware,
    this.breadcrumbs,
    this.extra = const {},
  });

  Map<String, dynamic> toMap() {
    return {
      'platform': platform,
      'app_version': appVersion,
      'os_version': osVersion,
      if (deviceModel != null) 'device_model': deviceModel,
      'screen_resolution': screenResolution,
      if (activeRoute != null) 'active_route': activeRoute,
      if (hardware != null) 'hardware': hardware!.toMap(),
      if (breadcrumbs != null && breadcrumbs!.isNotEmpty) 'breadcrumbs': breadcrumbs,
      ...extra,
    };
  }

  static Future<ReportDiagnostics> collectAsync(
    BuildContext context, {
    String? activeRoute,
    Map<String, dynamic>? extra,
  }) async {
    final screen = ScreenContext.of(context);
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);

    String platformName = 'windows';
    String osVer = 'Windows';
    try {
      if (!kIsWeb) {
        platformName = defaultTargetPlatform.name;
        osVer = defaultTargetPlatform.name;
      } else {
        platformName = 'web';
        osVer = 'Web Browser';
      }
    } catch (_) {}

    final resStr =
        '${size.width.toInt()}x${size.height.toInt()} (DPR: ${dpr.toStringAsFixed(1)}, ${screen.sizeClass.name})';

    SystemHardwareMetrics? hwMetrics;
    try {
      hwMetrics = await SystemHardwareMetrics.collect(context);
    } catch (_) {}

    final crumbs = BreadcrumbTracker.getRecent();

    return ReportDiagnostics(
      platform: platformName,
      appVersion: AppConstants.appVersion,
      osVersion: osVer,
      deviceModel: hwMetrics?.deviceModel,
      screenResolution: resStr,
      activeRoute: activeRoute,
      hardware: hwMetrics,
      breadcrumbs: crumbs,
      extra: extra ?? const {},
    );
  }

  static ReportDiagnostics collect(
    BuildContext context, {
    String? activeRoute,
    Map<String, dynamic>? extra,
  }) {
    final screen = ScreenContext.of(context);
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);

    String platformName = 'windows';
    String osVer = 'Windows';
    try {
      if (!kIsWeb) {
        platformName = defaultTargetPlatform.name;
        osVer = defaultTargetPlatform.name;
      } else {
        platformName = 'web';
        osVer = 'Web Browser';
      }
    } catch (_) {}

    final resStr =
        '${size.width.toInt()}x${size.height.toInt()} (DPR: ${dpr.toStringAsFixed(1)}, ${screen.sizeClass.name})';

    return ReportDiagnostics(
      platform: platformName,
      appVersion: AppConstants.appVersion,
      osVersion: osVer,
      screenResolution: resStr,
      activeRoute: activeRoute,
      breadcrumbs: BreadcrumbTracker.getRecent(),
      extra: extra ?? const {},
    );
  }
}

class ReportNotifier extends StateNotifier<ReportSubmitState> {
  final Ref _ref;
  final Dio _dio;
  static const _offlineQueueKey = 'offline_report_queue';

  ReportNotifier(this._ref, this._dio) : super(const ReportSubmitIdle()) {
    // Attempt background sync of queued offline reports if any
    syncQueuedReports();
  }

  void reset() {
    state = const ReportSubmitIdle();
  }

  Future<void> syncQueuedReports() async {
    try {
      final box = _ref.read(settingsCacheBoxProvider);
      final rawList = box.get(_offlineQueueKey);
      if (rawList is! List || rawList.isEmpty) return;

      final activity = _ref.read(activityProvider.notifier);
      activity.startTask(
        'offline_reports',
        title: 'Offline Reports Sync',
        description: 'Synchronizing ${rawList.length} queued reports...',
      );

      final remaining = <Map<String, dynamic>>[];
      for (final item in rawList) {
        if (item is Map) {
          final payload = Map<String, dynamic>.from(item);
          try {
            await _dio.post('/reports', data: payload);
          } catch (_) {
            remaining.add(payload);
          }
        }
      }
      if (remaining.isEmpty) {
        await box.delete(_offlineQueueKey);
        activity.completeTask('offline_reports', description: 'All offline reports synchronized');
      } else {
        await box.put(_offlineQueueKey, remaining);
        activity.completeTask(
          'offline_reports',
          description: '${rawList.length - remaining.length} synced, ${remaining.length} pending',
        );
      }
    } catch (_) {}
  }

  Future<void> submitReport({
    required String category,
    required String title,
    required String description,
    String severity = 'medium',
    String? stepsToReproduce,
    String? expectedBehavior,
    String? actualBehavior,
    String? targetType,
    String? targetId,
    Map<String, dynamic>? targetMetadata,
    String? reporterEmail,
    required ReportDiagnostics diagnostics,
    String? screenshotBase64,
  }) async {
    state = const ReportSubmitting();

    final payload = <String, dynamic>{
      'category': category,
      'title': title.trim(),
      'description': description.trim(),
      'severity': severity,
      'platform': diagnostics.platform,
      'app_version': diagnostics.appVersion,
      'os_version': diagnostics.osVersion,
      if (diagnostics.deviceModel != null) 'device_model': diagnostics.deviceModel,
      'screen_resolution': diagnostics.screenResolution,
      if (diagnostics.activeRoute != null) 'active_route': diagnostics.activeRoute,
      if (stepsToReproduce != null && stepsToReproduce.trim().isNotEmpty)
        'steps_to_reproduce': stepsToReproduce.trim(),
      if (expectedBehavior != null && expectedBehavior.trim().isNotEmpty)
        'expected_behavior': expectedBehavior.trim(),
      if (actualBehavior != null && actualBehavior.trim().isNotEmpty)
        'actual_behavior': actualBehavior.trim(),
      if (targetType != null && targetType.isNotEmpty) 'target_type': targetType,
      if (targetId != null && targetId.isNotEmpty) 'target_id': targetId,
      if (targetMetadata != null && targetMetadata.isNotEmpty) 'target_metadata': targetMetadata,
      if (reporterEmail != null && reporterEmail.trim().isNotEmpty)
        'reporter_email': reporterEmail.trim(),
      'diagnostics': diagnostics.toMap(),
      if (screenshotBase64 != null && screenshotBase64.isNotEmpty)
        'screenshot_base64': screenshotBase64,
    };

    try {
      final res = await _dio.post('/reports', data: payload);
      final data = res.data as Map<String, dynamic>;
      final ticketId = (data['ticket_id'] as String?) ?? 'REP-2026';
      state = ReportSubmitSuccess(ticketId: ticketId);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.unknown) {
        // Queue for background retry
        try {
          final box = _ref.read(settingsCacheBoxProvider);
          final rawList = box.get(_offlineQueueKey);
          final list = rawList is List
              ? rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
              : <Map<String, dynamic>>[];
          list.add(payload);
          await box.put(_offlineQueueKey, list);
          state = const ReportSubmitSuccess(
            ticketId: 'QUEUED-OFFLINE',
            isQueuedOffline: true,
          );
          return;
        } catch (_) {}
      }
      state = ReportSubmitFailure(AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'issue report'));
    } catch (e) {
      state = ReportSubmitFailure(AppErrorFormatter.friendlyMessage(e, fallbackSubject: 'issue report'));
    }
  }

  Future<UserReportModel?> checkTicketStatus(String ticketId) async {
    try {
      final res = await _dio.get('/reports/ticket/${ticketId.trim().toUpperCase()}');
      return UserReportModel.fromJson(res.data as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}

final reportProvider = StateNotifierProvider<ReportNotifier, ReportSubmitState>((ref) {
  return ReportNotifier(ref, ref.watch(dioProvider));
});
