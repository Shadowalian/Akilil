/// Every time in Akilil is shown on the viewer's own clock (their phone's
/// time zone), in 12-hour format with AM/PM. The server stores real
/// instants; the apps send their time zone so "Tuesday" means the
/// viewer's Tuesday.
library;

import 'browser_tz.dart';

/// Today's date on this phone, as a plain local date (midnight).
DateTime localToday() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// This phone's UTC offset on a given day, as the server expects it:
/// "+03:00", "-05:00", "+05:30". Uses that day's offset, so daylight
/// saving is right for future dates.
String tzOffsetFor([DateTime? day]) {
  final d = day ?? DateTime.now();
  final offset = DateTime(d.year, d.month, d.day, 12).timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final mins = offset.inMinutes.abs();
  return '$sign${(mins ~/ 60).toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}';
}

/// The time zone to send the server, as a name every server version
/// accepts: the browser's own zone on web ("Europe/London"); on phones the
/// common zone for the offset (UTC+3 is Ethiopia's), else the offset itself.
String deviceTimeZone([DateTime? day]) {
  final named = browserTimeZone();
  if (named != null) return named;
  return switch (tzOffsetFor(day)) {
    '+03:00' => 'Africa/Addis_Ababa',
    '+00:00' => 'UTC',
    final offset => offset,
  };
}

/// A short name for the viewer's time zone: "EAT", or "GMT+3" when the
/// phone only reports an offset.
String yourTimeZoneLabel() {
  final now = DateTime.now();
  final name = now.timeZoneName;
  if (RegExp(r'^[A-Za-z]{2,5}$').hasMatch(name) && name != 'UTC' && name != 'GMT') return name;
  final o = now.timeZoneOffset;
  if (o == Duration.zero) return 'GMT';
  final h = o.inMinutes.abs() ~/ 60;
  final m = o.inMinutes.abs() % 60;
  return 'GMT${o.isNegative ? '-' : '+'}$h${m == 0 ? '' : ':${m.toString().padLeft(2, '0')}'}';
}

/// "8:00 AM" for an hour and minute, never "08:00".
String time12(int hour, int minute) {
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h:${minute.toString().padLeft(2, '0')} ${hour < 12 ? 'AM' : 'PM'}';
}
