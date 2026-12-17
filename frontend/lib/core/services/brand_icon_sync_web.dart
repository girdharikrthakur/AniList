import 'dart:js_interop';
import 'dart:js_interop_unsafe';

Future<void> applyPlatformBrandIcon({required bool isPro}) async {
  try {
    final doc = globalContext.getProperty<JSObject?>('document'.toJS);
    if (doc == null) return;
    final head = doc.getProperty<JSObject?>('head'.toJS);
    if (head == null) return;

    final faviconHref = isPro ? 'favicon_pro.png' : 'favicon.png';
    final appleIconHref =
        isPro ? 'icons/Icon-pro-192.png' : 'icons/Icon-192.png';

    final links = head.callMethod<JSObject?>('querySelectorAll'.toJS, 'link'.toJS);
    if (links == null) return;
    final length = links.getProperty<JSNumber?>('length'.toJS)?.toDartInt ?? 0;
    for (var i = 0; i < length; i++) {
      final node = links.callMethod<JSObject?>('item'.toJS, i.toJS);
      if (node == null) continue;
      final rel =
          (node.getProperty<JSString?>('rel'.toJS)?.toDart ?? '').toLowerCase();
      if (rel == 'icon' || rel == 'shortcut icon') {
        node.setProperty('href'.toJS, faviconHref.toJS);
      } else if (rel == 'apple-touch-icon') {
        node.setProperty('href'.toJS, appleIconHref.toJS);
      }
    }
  } catch (_) {
    // Non-DOM test environment safeguard.
  }
}
