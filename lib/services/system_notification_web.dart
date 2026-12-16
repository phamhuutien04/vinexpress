import 'dart:js_interop';

@JS('Notification')
extension type _WebNotification._(JSObject _) implements JSObject {
  external factory _WebNotification(String title, [_WebNotificationOptions? options]);
  external static String get permission;
  external static JSPromise<JSString> requestPermission();
}

@JS()
@anonymous
extension type _WebNotificationOptions._(JSObject _) implements JSObject {
  external factory _WebNotificationOptions({String? body, String? icon});
}

Future<bool> showWebBrowserNotification({
  required String title,
  required String body,
}) async {
  try {
    var current = _WebNotification.permission;
    if (current != 'granted') {
      final result = await _WebNotification.requestPermission().toDart;
      current = result.toDart;
    }
    if (current != 'granted') return false;
    _WebNotification(
      title,
      _WebNotificationOptions(
        body: body,
        icon: 'icons/Icon-192.png',
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}
