import 'single_instance_guard_stub.dart'
    if (dart.library.js_interop) 'single_instance_guard_web.dart';

/// Coordinates single-instance enforcement in Dart-managed runtimes (Web tabs)
/// while native runners (Windows, Linux, Android, macOS, iOS) enforce OS-level uniqueness.
class SingleInstanceGuard {
  SingleInstanceGuard._();

  static final SingleInstanceGuard instance = SingleInstanceGuard._();
  final SingleInstanceGuardImpl _impl = SingleInstanceGuardImpl();

  /// Attempts to acquire the active application instance lock.
  /// Returns `true` if this instance owns the lock (or on native platforms where
  /// the OS runner has already enforced single-instance startup).
  Future<bool> acquire() => _impl.acquire();

  /// Releases any Dart-held instance lock (primarily for Web teardown/tests).
  Future<void> release() => _impl.release();
}
