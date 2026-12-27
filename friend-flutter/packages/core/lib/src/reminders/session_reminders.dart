import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../util/i18n.dart';

/// One booked session, as the reminders need it.
@immutable
class UpcomingSession {
  const UpcomingSession({
    required this.id,
    required this.startsAt,
    required this.opensAt,
    required this.closesAt,
    this.withName = '',
    this.status = '',
  });

  /// From an appointment in the API, or null when it cannot be joined
  /// (cancelled, finished, not accepted yet).
  static UpcomingSession? fromApi(Map<String, dynamic> a, {required String nameKey}) {
    final id = (a['id'] as num?)?.toInt();
    final start = DateTime.tryParse('${a['scheduled_at']}')?.toUtc();
    if (id == null || start == null) return null;
    if (const {'closed', 'ended'}.contains(a['join_state'])) return null;
    if (!const {'pending', 'confirmed', 'in_progress'}.contains(a['status'])) return null;
    final minutes = (a['duration_minutes'] as num?)?.toInt() ?? 50;
    final person = a[nameKey];
    return UpcomingSession(
      id: id,
      startsAt: start,
      opensAt: DateTime.tryParse('${a['join_opens_at']}')?.toUtc() ?? start.subtract(const Duration(minutes: 15)),
      closesAt: DateTime.tryParse('${a['join_closes_at']}')?.toUtc() ?? start.add(Duration(minutes: minutes + 15)),
      withName: person is Map ? '${person['name'] ?? ''}' : '',
      status: '${a['status']}',
    );
  }

  final int id;
  final DateTime startsAt;
  final DateTime opensAt;
  final DateTime closesAt;
  final String withName;
  final String status;

  bool isOpen(DateTime now) => !now.isBefore(opensAt) && now.isBefore(closesAt);
}

@immutable
class PlannedReminder {
  const PlannedReminder(this.notificationId, this.sessionId, this.at, this.starting);

  final int notificationId;
  final int sessionId;
  final DateTime at;

  /// True for "it is time", false for "in 10 minutes".
  final bool starting;

  String get key => '$notificationId@${at.millisecondsSinceEpoch}';
}

/// The reminders still ahead for these sessions. Phones cap how many alarms
/// an app may hold, so only the next 20 sessions count.
List<PlannedReminder> planReminders(Iterable<UpcomingSession> sessions, DateTime now) {
  final next = sessions.where((s) => s.startsAt.isAfter(now)).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  return [
    for (final s in next.take(20)) ...[
      if (s.startsAt.subtract(const Duration(minutes: 10)).isAfter(now))
        PlannedReminder(s.id * 2, s.id, s.startsAt.subtract(const Duration(minutes: 10)), false),
      PlannedReminder(s.id * 2 + 1, s.id, s.startsAt, true),
    ],
  ];
}

/// Notifications the phone itself shows, with or without internet and with
/// the app closed. Nothing private is written on them: they can appear on a
/// locked screen.
class SessionReminders {
  SessionReminders._();
  static final instance = SessionReminders._();

  final _plugin = FlutterLocalNotificationsPlugin();
  final _planned = <String>{};
  void Function(int sessionId)? _onJoin;
  int? _waiting;
  Future<bool>? _starting;
  var _asked = false;
  var _lateIsFine = false;

  /// The phone will not promise to ring at the exact minute.
  bool get mayBeLate => _inexact && !_lateIsFine;
  var _inexact = false;

  void lateIsFine() => _lateIsFine = true;

  /// Opens the phone's own "allow alarms" page. The next [sync] sees the answer.
  Future<void> allowOnTime() async {
    _lateIsFine = true;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  var _queue = Future<void>.value();

  /// Where a tap goes. A tap that opened the app waits here until the app
  /// is ready (signed in) and asks.
  set onJoin(void Function(int sessionId)? handler) {
    _onJoin = handler;
    final id = _waiting;
    if (handler != null && id != null) {
      _waiting = null;
      handler(id);
    }
  }

  void Function(Map<String, dynamic> data)? _onNotice;

  /// The channel the server's notices use. It must exist before the first one.
  Future<void> prepareNotices(void Function(Map<String, dynamic> data) onOpen) async {
    _onNotice = onOpen;
    if (!await _start()) return;
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(
          AndroidNotificationChannel(
            'akilil_default',
            coreTrx('Messages and bookings', 'መልዕክቶችና ቀጠሮዎች'),
            importance: Importance.max,
          ),
        );
  }

  /// A server notice that arrived while the app is open.
  Future<void> showNotice(String title, String body, Map<String, dynamic> data) async {
    if (!await _start()) return;
    await _plugin.show(
      // Well away from the ids of planned reminders (session id x 2).
      0x40000000 + DateTime.now().millisecondsSinceEpoch % 0x3fffffff,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'akilil_default',
          coreTrx('Messages and bookings', 'መልዕክቶችና ቀጠሮዎች'),
          importance: Importance.max,
          priority: Priority.high,
          color: const Color(0xFF0EA5B7),
        ),
      ),
      payload: jsonEncode(data),
    );
  }

  void _tapped(String? payload) {
    if (payload != null && payload.startsWith('{')) {
      _onNotice?.call((jsonDecode(payload) as Map).cast<String, dynamic>());
      return;
    }
    final id = int.tryParse(payload ?? '');
    if (id == null) return;
    final go = _onJoin;
    go == null ? _waiting = id : go(id);
  }

  Future<bool> _start() => _starting ??= () async {
    if (kIsWeb) return false;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_akilil'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) => _tapped(r.payload),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) _tapped(launch!.notificationResponse?.payload);
      // Alarms from an earlier run may be for sessions that moved.
      await _plugin.cancelAll();
      return true;
    } catch (e) {
      debugPrint('Reminders unavailable: $e');
      return false;
    }
  }();

  Future<void> _askOnce() async {
    if (_asked) return;
    _asked = true;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    await ios?.requestPermissions(alert: true, sound: true);
  }

  /// Make the phone's alarms match [sessions]: new and moved ones are set,
  /// cancelled ones disappear. Cheap to call often.
  Future<void> sync(List<UpcomingSession> sessions) => _queue = _queue.then((_) => _sync(sessions)).catchError((_) {});

  Future<void> _sync(List<UpcomingSession> sessions) async {
    if (!await _start()) return;
    final plan = planReminders(sessions, DateTime.now().toUtc());
    final keys = {for (final p in plan) p.key};
    final stillShown = {
      for (final s in sessions) ...[s.id * 2, s.id * 2 + 1],
    };

    for (final key in _planned.difference(keys).toList()) {
      _planned.remove(key);
      final id = int.parse(key.split('@').first);
      // One that simply went off stays on screen; a cancelled one goes.
      final moved = plan.any((p) => p.notificationId == id);
      if (moved || !stillShown.contains(id)) await _plugin.cancel(id);
    }
    if (plan.isEmpty) return;

    await _askOnce();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final exact = await android?.canScheduleExactNotifications() ?? true;
    // Just allowed: set the waiting ones again, this time to the minute.
    if (exact && _inexact) _planned.clear();
    _inexact = !exact;
    for (final p in plan) {
      if (_planned.contains(p.key)) continue;
      await _plugin.zonedSchedule(
        p.notificationId,
        p.starting
            ? coreTrx('Your session is starting', 'ቆይታዎ እየጀመረ ነው')
            : coreTrx('Your session starts in 10 minutes', 'ቆይታዎ ከ10 ደቂቃ በኋላ ይጀምራል'),
        p.starting
            ? coreTrx('Tap to join the video call.', 'የቪዲዮ ጥሪውን ለመቀላቀል ይንኩ።')
            : coreTrx('The room is open. Tap to join.', 'ክፍሉ ክፍት ነው። ለመቀላቀል ይንኩ።'),
        tz.TZDateTime.from(p.at, tz.UTC),
        _look(p.starting),
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: '${p.sessionId}',
      );
      _planned.add(p.key);
    }
  }

  NotificationDetails _look(bool starting) => NotificationDetails(
    android: AndroidNotificationDetails(
      'sessions',
      coreTrx('Session reminders', 'የቆይታ ማስታወሻዎች'),
      channelDescription: coreTrx('When a session is about to start.', 'ቆይታ ሊጀምር ሲል።'),
      importance: Importance.max,
      priority: Priority.max,
      category: starting ? AndroidNotificationCategory.call : AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.public,
      color: const Color(0xFF0EA5B7),
      // Gone by itself once it is no longer true.
      timeoutAfter: (starting ? 30 : 10) * 60 * 1000,
      actions: [
        AndroidNotificationAction('join', coreTrx('Join now', 'አሁን ይቀላቀሉ'), showsUserInterface: true, cancelNotification: true),
      ],
    ),
    iOS: const DarwinNotificationDetails(interruptionLevel: InterruptionLevel.timeSensitive),
  );

  /// In the room already: no need to call them to it.
  Future<void> joined(int sessionId) async {
    if (!await _start()) return;
    try {
      await _plugin.cancel(sessionId * 2);
      await _plugin.cancel(sessionId * 2 + 1);
    } catch (_) {}
  }

  /// Signed out: this phone must not announce someone's sessions.
  Future<void> clear() => _queue = _queue
      .then((_) async {
        if (!await _start()) return;
        _planned.clear();
        _waiting = null;
        await _plugin.cancelAll();
      })
      .catchError((_) {});
}
