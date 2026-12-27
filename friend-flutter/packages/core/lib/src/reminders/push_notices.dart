import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../util/i18n.dart';
import 'session_reminders.dart';

/// Notices from the server, also when the app is closed (Firebase). In a
/// build without google-services.json this quietly does nothing, and the
/// phone's own session reminders do the work.
class PushNotices {
  PushNotices._();
  static final instance = PushNotices._();

  String? _token;
  final _listening = <StreamSubscription<Object?>>[];
  var _run = 0;

  /// Goes up with every notice that arrives while the app is open, so a page
  /// can fetch what is new.
  final arrived = ValueNotifier<int>(0);

  /// This phone's address, once the server knows it. Sent along at sign-out.
  String? get token => _token;

  /// The server reaches this phone, so it need not remind by itself as well.
  bool get active => _token != null;

  /// Call when someone is signed in. [register] tells our server the token;
  /// [onOpen] gets the data of a tapped notice.
  Future<void> start({
    required Future<void> Function(Map<String, dynamic> device) register,
    required void Function(Map<String, dynamic> data) onOpen,
  }) async {
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.windows) return;
    final run = ++_run;
    bool gone() => run != _run;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      await SessionReminders.instance.prepareNotices(onOpen);
      await messaging.requestPermission();
      if (gone()) return;

      Future<void> send(String token) async {
        await register({
          'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
          'push_token': token,
          'locale': coreLanguageCode,
        });
        if (!gone()) _token = token;
      }

      _listening
        ..add(messaging.onTokenRefresh.listen((t) => send(t).catchError((_) {})))
        ..add(FirebaseMessaging.onMessageOpenedApp.listen((m) => onOpen(m.data)))
        // Android shows nothing by itself while the app is open.
        ..add(FirebaseMessaging.onMessage.listen((m) {
          arrived.value++;
          final n = m.notification;
          if (n != null) SessionReminders.instance.showNotice(n.title ?? '', n.body ?? '', m.data);
        }));

      final opened = await messaging.getInitialMessage();
      if (opened != null && !gone()) onOpen(opened.data);
      // No internet, or our server is away: try again, a little later each time.
      for (var wait = 5; !gone(); wait = (wait * 2).clamp(5, 600)) {
        try {
          final token = await messaging.getToken();
          if (token != null && !gone()) await send(token);
          return;
        } catch (_) {
          await Future<void>.delayed(Duration(seconds: wait));
        }
      }
    } catch (e) {
      debugPrint('Push unavailable: $e');
    }
  }

  void stop() {
    _run++;
    _token = null;
    for (final s in _listening) {
      s.cancel();
    }
    _listening.clear();
  }
}
