import 'package:flutter/services.dart';

/// Phone-side help during a call: keep the screen on, play it out loud, and
/// shrink it to a small floating window when the person switches to another app.
/// Implemented in each app's MainActivity; a no-op anywhere else.
class CallDevice {
  CallDevice._();

  /// A call page is open right now.
  static bool active = false;

  static const _channel = MethodChannel('akilil/call');

  static Future<void> begin(void Function(bool floating) onFloating) async {
    active = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'floating') onFloating(call.arguments == true);
    });
    await _set(true);
  }

  static Future<void> end() async {
    active = false;
    _channel.setMethodCallHandler(null);
    await _set(false);
  }

  static Future<void> _set(bool on) => _ask('inCall', on);

  /// Send the call to the loudspeaker (or headphones). Safe to repeat.
  static Future<void> voice() => _ask('voice');

  static Future<void> _ask(String what, [Object? value]) async {
    try {
      await _channel.invokeMethod<void>(what, value);
    } catch (_) {}
  }
}
