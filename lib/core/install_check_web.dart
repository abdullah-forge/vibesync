import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// iPhones and iPads cannot install from a prompt; people add the page from the Share menu.
bool get canAddToHomeScreen {
  try {
    final nav = globalContext['navigator'] as JSObject;
    final ua = (nav['userAgent'] as JSString).toDart;
    final touch = (nav['maxTouchPoints'] as JSNumber?)?.toDartInt ?? 0;
    // iPadOS reports itself as a Mac, but a Mac has no touch screen.
    final ios = RegExp('iPhone|iPad|iPod').hasMatch(ua) || (ua.contains('Macintosh') && touch > 1);
    final installed = nav['standalone']?.dartify() == true;
    return ios && !installed;
  } catch (_) {
    return false;
  }
}
