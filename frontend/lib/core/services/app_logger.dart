import 'dart:collection';
import 'dart:developer' as developer;

enum AppLogLevel { debug, info, warning, error }

class AppLogEntry {
  final DateTime timestamp;
  final AppLogLevel level;
  final String source;
  final String message;
  final String? detail;

  const AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.source,
    required this.message,
    this.detail,
  });
}

/// Structured application logger with bounded in-memory ring buffer for diagnostics.
class AppLogger {
  AppLogger._();
  static final AppLogger instance = AppLogger._();

  static const int maxEntries = 150;
  final ListQueue<AppLogEntry> _entries = ListQueue<AppLogEntry>();

  List<AppLogEntry> get recentEntries => List.unmodifiable(_entries);

  void log(
    AppLogLevel level,
    String source,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? detail,
  }) {
    final entry = AppLogEntry(
      timestamp: DateTime.now().toUtc(),
      level: level,
      source: source,
      message: message,
      detail: detail ?? error?.toString(),
    );
    if (_entries.length >= maxEntries) {
      _entries.removeFirst();
    }
    _entries.addLast(entry);

    final numericLevel = switch (level) {
      AppLogLevel.debug => 500,
      AppLogLevel.info => 800,
      AppLogLevel.warning => 900,
      AppLogLevel.error => 1000,
    };
    developer.log(
      detail != null ? '$message ($detail)' : message,
      name: 'AniTrack.$source',
      level: numericLevel,
      error: error,
      stackTrace: stackTrace,
    );
  }

  void debug(String source, String message, {String? detail}) =>
      log(AppLogLevel.debug, source, message, detail: detail);

  void info(String source, String message, {String? detail}) =>
      log(AppLogLevel.info, source, message, detail: detail);

  void warning(String source, String message, {Object? error, String? detail}) =>
      log(AppLogLevel.warning, source, message, error: error, detail: detail);

  void error(
    String source,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? detail,
  }) =>
      log(
        AppLogLevel.error,
        source,
        message,
        error: error,
        stackTrace: stackTrace,
        detail: detail,
      );

  void clear() => _entries.clear();
}
