import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

class SingleInstanceGuardImpl {
  static const String _lockName = 'anitrack_single_instance_v1';
  static const String _channelName = 'anitrack_single_instance_bc';
  static const String _leaseKey = 'anitrack_single_instance_lease_v1';

  final String _tabId =
      '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1 << 24)}';

  Completer<void>? _webLockHoldCompleter;
  Timer? _leaseHeartbeat;
  JSObject? _channel;
  bool _acquired = false;

  Future<bool> acquire() async {
    if (_acquired) return true;

    _setupBroadcastListener();

    final acquiredViaLocks = await _tryAcquireWebLock();
    if (acquiredViaLocks != null) {
      if (acquiredViaLocks) {
        _acquired = true;
        return true;
      }
      _notifyExistingTab();
      return false;
    }

    // Fallback when navigator.locks is unavailable (e.g. non-secure HTTP origin).
    final aliveOtherTab = await _probeOtherTabViaStorageAndChannel();
    if (aliveOtherTab) {
      _notifyExistingTab();
      return false;
    }

    _claimLocalStorageLease();
    _acquired = true;
    return true;
  }

  void _setupBroadcastListener() {
    if (_channel != null) return;
    try {
      final ctor = globalContext['BroadcastChannel'];
      if (ctor.isA<JSFunction>()) {
        final channel =
            (ctor as JSFunction).callAsConstructor<JSObject>(_channelName.toJS);
        channel['onmessage'] = ((JSObject event) {
          final data = event['data'];
          if (!data.isA<JSString>()) return;
          final msg = (data as JSString).toDart;
          if (msg == 'PING_ACTIVE' && _acquired) {
            channel.callMethod<JSAny?>('postMessage'.toJS, 'PONG_ACTIVE:$_tabId'.toJS);
            try {
              final win = globalContext['window'];
              if (win.isA<JSObject>()) {
                (win as JSObject).callMethod<JSAny?>('focus'.toJS);
              }
            } catch (_) {}
          }
        }).toJS;
        _channel = channel;
      }
    } catch (_) {}
  }

  void _notifyExistingTab() {
    try {
      _channel?.callMethod<JSAny?>('postMessage'.toJS, 'PING_ACTIVE'.toJS);
    } catch (_) {}
  }

  Future<bool?> _tryAcquireWebLock() async {
    try {
      final nav = globalContext['navigator'];
      if (!nav.isA<JSObject>()) return null;
      final locks = (nav as JSObject)['locks'];
      if (!locks.isA<JSObject>()) return null;

      final resultCompleter = Completer<bool?>();
      final options = JSObject();
      options['ifAvailable'] = true.toJS;

      final callback = ((JSAny? lock) {
        if (lock == null || lock.isUndefined || lock.isNull) {
          if (!resultCompleter.isCompleted) {
            resultCompleter.complete(false);
          }
          return Future<void>.value().toJS;
        }
        final holdCompleter = Completer<void>();
        _webLockHoldCompleter = holdCompleter;
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete(true);
        }
        return holdCompleter.future.toJS;
      }).toJS;

      final lockPromise = (locks as JSObject).callMethod<JSPromise<JSAny?>>(
        'request'.toJS,
        _lockName.toJS,
        options,
        callback,
      );

      // Attach error handler in case browser rejects Web Locks access.
      unawaited(
        lockPromise.toDart.catchError((Object _) {
          if (!resultCompleter.isCompleted) {
            resultCompleter.complete(null);
          }
          return null;
        }),
      );

      return await resultCompleter.future.timeout(
        const Duration(milliseconds: 350),
        onTimeout: () => null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> _probeOtherTabViaStorageAndChannel() async {
    try {
      final storage = _localStorage();
      if (storage == null) return false;
      final raw = storage.callMethod<JSAny?>('getItem'.toJS, _leaseKey.toJS);
      if (!raw.isA<JSString>()) return false;
      final val = (raw as JSString).toDart;
      final parts = val.split(':');
      if (parts.length != 2) return false;
      final ownerId = parts[0];
      final ts = int.tryParse(parts[1]) ?? 0;
      if (ownerId == _tabId) return false;
      final ageMs = DateTime.now().millisecondsSinceEpoch - ts;
      if (ageMs >= 0 && ageMs < 4000) {
        return true;
      }
    } catch (_) {}
    return false;
  }

  void _claimLocalStorageLease() {
    void writeLease() {
      try {
        final storage = _localStorage();
        storage?.callMethod<JSAny?>(
          'setItem'.toJS,
          _leaseKey.toJS,
          '$_tabId:${DateTime.now().millisecondsSinceEpoch}'.toJS,
        );
      } catch (_) {}
    }

    writeLease();
    _leaseHeartbeat?.cancel();
    _leaseHeartbeat = Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => writeLease(),
    );
  }

  JSObject? _localStorage() {
    try {
      final ls = globalContext['localStorage'];
      if (ls.isA<JSObject>()) return ls as JSObject;
    } catch (_) {}
    return null;
  }

  Future<void> release() async {
    _acquired = false;
    _leaseHeartbeat?.cancel();
    _leaseHeartbeat = null;

    if (_webLockHoldCompleter != null && !_webLockHoldCompleter!.isCompleted) {
      _webLockHoldCompleter!.complete();
      _webLockHoldCompleter = null;
    }

    try {
      final storage = _localStorage();
      final raw = storage?.callMethod<JSAny?>('getItem'.toJS, _leaseKey.toJS);
      if (raw.isA<JSString>() && (raw as JSString).toDart.startsWith('$_tabId:')) {
        storage?.callMethod<JSAny?>('removeItem'.toJS, _leaseKey.toJS);
      }
    } catch (_) {}

    try {
      _channel?.callMethod<JSAny?>('close'.toJS);
      _channel = null;
    } catch (_) {}
  }
}
