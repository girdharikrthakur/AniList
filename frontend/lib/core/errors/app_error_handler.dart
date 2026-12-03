import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Semantic categories for user-facing error presentation.
enum AppErrorKind {
  notFound,
  network,
  timeout,
  unauthorized,
  forbidden,
  rateLimited,
  server,
  validation,
  cancelled,
  format,
  unknown,
}

/// Human-friendly error description safe to render in dialogs and fallback pages.
class FriendlyError {
  final AppErrorKind kind;
  final String title;
  final String message;
  final String? actionHint;

  const FriendlyError({
    required this.kind,
    required this.title,
    required this.message,
    this.actionHint,
  });

  IconData get icon {
    switch (kind) {
      case AppErrorKind.notFound:
        return Symbols.search_off_rounded;
      case AppErrorKind.network:
        return Symbols.wifi_off_rounded;
      case AppErrorKind.timeout:
        return Symbols.hourglass_disabled_rounded;
      case AppErrorKind.unauthorized:
      case AppErrorKind.forbidden:
        return Symbols.lock_rounded;
      case AppErrorKind.rateLimited:
        return Symbols.speed_rounded;
      case AppErrorKind.server:
        return Symbols.cloud_off_rounded;
      case AppErrorKind.validation:
      case AppErrorKind.format:
        return Symbols.info_rounded;
      case AppErrorKind.cancelled:
        return Symbols.cancel_rounded;
      case AppErrorKind.unknown:
        return Symbols.error_outline_rounded;
    }
  }
}

/// Converts any exception, [DioException], [Error], or raw message into a
/// clean, user-friendly [FriendlyError] with no technical internals leaked.
class AppErrorFormatter {
  AppErrorFormatter._();

  static final RegExp _rawExceptionPrefix = RegExp(
    r'^(?:Failed to [^:]+:\s*)?(?:DioException\s*\[[^\]]*\]:?\s*|Exception:\s*|Error:\s*|FormatException:\s*|ClientException:\s*)+',
    caseSensitive: false,
  );

  static FriendlyError format(
    Object error, {
    String? fallbackSubject,
  }) {
    BreadcrumbTracker.recordError(error.toString());
    if (error is FriendlyError) return error;

    if (error is DioException) {
      return _formatDio(error, fallbackSubject: fallbackSubject);
    }

    if (error is TimeoutException) {
      return const FriendlyError(
        kind: AppErrorKind.timeout,
        title: 'Request Timed Out',
        message: 'This took longer than expected to respond.',
        actionHint: 'Please check your connection and try again in a moment.',
      );
    }

    if (error is FormatException) {
      return const FriendlyError(
        kind: AppErrorKind.format,
        title: 'Invalid Data Format',
        message: 'The received data could not be read properly.',
        actionHint: 'Verify your input or try refreshing.',
      );
    }

    if (error is TypeError ||
        error is StateError ||
        error is RangeError ||
        error is ArgumentError) {
      return FriendlyError(
        kind: AppErrorKind.unknown,
        title: 'Unable to Open Content',
        message: _subjectUnavailableMessage(fallbackSubject),
        actionHint: 'Please try again or choose another item.',
      );
    }

    return _formatFromText(error.toString(), fallbackSubject: fallbackSubject);
  }

  static String friendlyMessage(
    Object error, {
    String? fallbackSubject,
  }) {
    return format(error, fallbackSubject: fallbackSubject).message;
  }

  static FriendlyError _formatDio(
    DioException err, {
    String? fallbackSubject,
  }) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const FriendlyError(
          kind: AppErrorKind.timeout,
          title: 'Connection Timed Out',
          message: 'The server took too long to respond.',
          actionHint: 'Check your network stability and try again.',
        );

      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return const FriendlyError(
          kind: AppErrorKind.network,
          title: 'Connection Unavailable',
          message: 'We could not reach the AniTrack server right now.',
          actionHint: 'Make sure you are online and the backend service is running.',
        );

      case DioExceptionType.cancel:
        return const FriendlyError(
          kind: AppErrorKind.cancelled,
          title: 'Request Cancelled',
          message: 'The request was cancelled before it completed.',
        );

      case DioExceptionType.badResponse:
        final status = err.response?.statusCode;
        final rawDetail = extractDetailMessage(err.response?.data) ?? err.message;
        return _formatHttpStatus(
          status,
          rawDetail,
          fallbackSubject: fallbackSubject,
        );

      case DioExceptionType.unknown:
        final inner = err.error?.toString() ?? err.message ?? '';
        return _formatFromText(inner, fallbackSubject: fallbackSubject);
    }
  }

  static FriendlyError _formatHttpStatus(
    int? status,
    String? rawDetail, {
    String? fallbackSubject,
  }) {
    final cleanedDetail = _sanitizeText(rawDetail);

    switch (status) {
      case 404:
        final effectiveSubject = (fallbackSubject != null && fallbackSubject.trim().isNotEmpty)
            ? fallbackSubject
            : ((rawDetail != null && (rawDetail.toLowerCase().contains('voice actor') || rawDetail.toLowerCase().contains('seiyuu')))
                ? 'voice actor'
                : null);
        return FriendlyError(
          kind: AppErrorKind.notFound,
          title: _notFoundTitle(effectiveSubject),
          message: _notFoundMessage(effectiveSubject),
          actionHint: (effectiveSubject != null && effectiveSubject.contains('voice actor'))
              ? 'Try picking a different voice actor or refreshing.'
              : 'Try refreshing the catalog or browsing another entry.',
        );
      case 401:
        return const FriendlyError(
          kind: AppErrorKind.unauthorized,
          title: 'Sign-In Required',
          message: 'Your session is missing or has expired.',
          actionHint: 'Please sign in again to continue.',
        );
      case 403:
        return FriendlyError(
          kind: AppErrorKind.forbidden,
          title: 'Access Restricted',
          message: cleanedDetail ?? 'You do not have permission to view or modify this item.',
        );
      case 429:
        return const FriendlyError(
          kind: AppErrorKind.rateLimited,
          title: 'Too Many Requests',
          message: 'You are making requests a bit too quickly.',
          actionHint: 'Wait a few seconds before trying again.',
        );
      case 400:
      case 409:
      case 422:
        return FriendlyError(
          kind: AppErrorKind.validation,
          title: 'Invalid Request',
          message: cleanedDetail ?? 'Some details provided could not be processed.',
        );
      default:
        if (status != null && status >= 500) {
          return const FriendlyError(
            kind: AppErrorKind.server,
            title: 'Server Temporarily Unavailable',
            message: 'Something went wrong on our side while loading this data.',
            actionHint: 'Please try again in a moment.',
          );
        }
        return FriendlyError(
          kind: AppErrorKind.unknown,
          title: 'Unable to Load Content',
          message: cleanedDetail ?? _subjectUnavailableMessage(fallbackSubject),
          actionHint: 'Please try again.',
        );
    }
  }

  static FriendlyError _formatFromText(
    String raw, {
    String? fallbackSubject,
  }) {
    final lower = raw.toLowerCase();

    final effectiveSubject = (fallbackSubject != null && fallbackSubject.trim().isNotEmpty)
        ? fallbackSubject
        : ((lower.contains('voice actor') || lower.contains('seiyuu'))
            ? 'voice actor'
            : null);

    if (lower.contains('not found') || lower.contains('404')) {
      return FriendlyError(
        kind: AppErrorKind.notFound,
        title: _notFoundTitle(effectiveSubject),
        message: _notFoundMessage(effectiveSubject),
        actionHint: (effectiveSubject != null && effectiveSubject.contains('voice actor'))
            ? 'Try picking a different voice actor or refreshing.'
            : 'Try refreshing or picking a different title.',
      );
    }
    if (lower.contains('socketexception') ||
        lower.contains('connection refused') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('unable to connect')) {
      return const FriendlyError(
        kind: AppErrorKind.network,
        title: 'Connection Unavailable',
        message: 'Unable to connect to the AniTrack server.',
        actionHint: 'Check your internet connection and verify the server is running.',
      );
    }
    if (lower.contains('timed out') || lower.contains('timeout')) {
      return const FriendlyError(
        kind: AppErrorKind.timeout,
        title: 'Request Timed Out',
        message: 'The server took too long to respond.',
        actionHint: 'Please try again shortly.',
      );
    }
    if (lower.contains('401') || lower.contains('unauthorized')) {
      return const FriendlyError(
        kind: AppErrorKind.unauthorized,
        title: 'Sign-In Required',
        message: 'Please sign in to access this feature.',
      );
    }
    if (lower.contains('403') || lower.contains('forbidden')) {
      return const FriendlyError(
        kind: AppErrorKind.forbidden,
        title: 'Access Restricted',
        message: 'You do not have permission to view this content.',
      );
    }

    final sanitized = _sanitizeText(raw);
    if (sanitized != null && !looksTechnical(sanitized)) {
      return FriendlyError(
        kind: AppErrorKind.unknown,
        title: 'Something Went Wrong',
        message: sanitized,
        actionHint: 'Please try again.',
      );
    }

    return FriendlyError(
      kind: AppErrorKind.unknown,
      title: 'Something Went Wrong',
      message: _subjectUnavailableMessage(fallbackSubject),
      actionHint: 'Please try again in a moment.',
    );
  }

  /// Extracts a human-readable error message from API response payloads,
  /// including FastAPI/Pydantic 422 validation error lists.
  static String? extractDetailMessage(dynamic data) {
    if (data is Map) {
      final detail = data['detail'] ?? data['message'] ?? data['error'];
      if (detail is String && detail.trim().isNotEmpty) {
        return detail.trim();
      }
      if (detail is List && detail.isNotEmpty) {
        final messages = <String>[];
        for (final item in detail) {
          if (item is Map && item['msg'] is String) {
            var msg = (item['msg'] as String).trim();
            if (msg.startsWith('Value error, ')) {
              msg = msg.substring('Value error, '.length).trim();
            }
            if (msg.isNotEmpty) {
              messages.add(msg);
            }
          } else if (item is String && item.trim().isNotEmpty) {
            messages.add(item.trim());
          }
        }
        if (messages.isNotEmpty) {
          return messages.first;
        }
      }
    } else if (data is String && data.trim().isNotEmpty) {
      return data.trim();
    }
    return null;
  }

  static String? _sanitizeText(String? input) {
    if (input == null) return null;
    var text = input.trim();
    if (text.isEmpty) return null;
    text = text.replaceFirst(_rawExceptionPrefix, '').trim();
    // Strip embedded newline stack dumps if any exist
    final firstLine = text.split('\n').first.trim();
    if (firstLine.isEmpty || looksTechnical(firstLine)) {
      return null;
    }
    return firstLine;
  }

  static bool looksTechnical(String text) {
    final lower = text.toLowerCase();
    return lower.contains('dioexception') ||
        lower.contains('stacktrace') ||
        lower.contains('traceback') ||
        lower.contains('typeerror') ||
        lower.contains('null check operator') ||
        lower.contains('nosuchmethoderror') ||
        lower.contains('xmlhttprequest') ||
        lower.contains('socketexception') ||
        lower.contains('connection refused') ||
        lower.contains('failed host lookup') ||
        lower.contains('errno') ||
        lower.startsWith('instance of ');
  }

  static String _notFoundTitle(String? subject) {
    final s = subject?.trim().toLowerCase();
    if (s == null || s.isEmpty) return 'Content Not Found';
    if (s.contains('voice actor') || s.contains('actor') || s.contains('seiyuu')) return 'Voice Actor Unavailable';
    if (s.contains('anime')) return 'Anime Unavailable';
    if (s.contains('post')) return 'Post Unavailable';
    if (s.contains('schedule')) return 'Schedule Unavailable';
    if (s.contains('vibe')) return 'Vibe Search Unavailable';
    if (s.contains('party') || s.contains('room')) return 'Watch Party Room Unavailable';
    return 'Content Not Found';
  }

  static String _notFoundMessage(String? subject) {
    final s = subject?.trim().toLowerCase();
    if (s == null || s.isEmpty) {
      return 'The requested item could not be found or is no longer available.';
    }
    if (s.contains('voice actor') || s.contains('actor') || s.contains('seiyuu')) {
      return 'Voice actor data is not available.';
    }
    if (s.contains('anime')) {
      return 'This anime is not in our local catalog yet or could not be located.';
    }
    if (s.contains('post')) {
      return 'This post could not be found. It may have been removed.';
    }
    if (s.contains('schedule')) {
      return 'No broadcast schedule data was found for this selection.';
    }
    if (s.contains('party') || s.contains('room')) {
      return 'The requested watch party room could not be found.';
    }
    return 'The requested $subject could not be found.';
  }

  static String _subjectUnavailableMessage(String? subject) {
    final s = subject?.trim();
    if (s == null || s.isEmpty) {
      return 'We ran into a problem loading this content.';
    }
    if (s.toLowerCase().contains('voice actor') || s.toLowerCase().contains('seiyuu')) {
      return 'Voice actor data is not available.';
    }
    return 'We could not load $s right now.';
  }
}

/// Lightweight rolling ring buffer tracking recent non-fatal runtime events and errors.
class BreadcrumbItem {
  final DateTime timestamp;
  final String category;
  final String message;

  const BreadcrumbItem({
    required this.timestamp,
    required this.category,
    required this.message,
  });

  Map<String, dynamic> toMap() => {
        'time': timestamp.toIso8601String().substring(11, 19),
        'type': category,
        'msg': message,
      };
}

class BreadcrumbTracker {
  BreadcrumbTracker._();

  static const int _maxBreadcrumbs = 10;
  static final List<BreadcrumbItem> _breadcrumbs = [];

  static void record(String category, String message) {
    if (_breadcrumbs.length >= _maxBreadcrumbs) {
      _breadcrumbs.removeAt(0);
    }
    final safeMsg = _sanitizeBreadcrumb(message);
    _breadcrumbs.add(BreadcrumbItem(
      timestamp: DateTime.now(),
      category: category,
      message: safeMsg,
    ));
  }

  static void recordError(String message) => record('error', message);
  static void recordNavigation(String route) => record('nav', route);
  static void recordNetwork(String endpoint, int? status) =>
      record('net', '$endpoint [${status ?? 'ERR'}]');

  static List<Map<String, dynamic>> getRecent() {
    return _breadcrumbs.map((b) => b.toMap()).toList();
  }

  static void clear() {
    _breadcrumbs.clear();
  }

  static String _sanitizeBreadcrumb(String msg) {
    var clean = msg.replaceAllMapped(
      RegExp(r'(password|token|secret|authorization)=[^&\s]+', caseSensitive: false),
      (m) => '${m.group(1)}=REDACTED',
    );
    if (clean.length > 140) {
      clean = '${clean.substring(0, 137)}...';
    }
    return clean;
  }
}
