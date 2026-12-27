import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';

/// Wording shared by the dashboard's "Up next" and the Sessions list, so the
/// same session is always described the same way.

DateTime? sessionStart(Map<String, dynamic> appt) =>
    DateTime.tryParse(appt['scheduled_at'] as String? ?? '')?.toLocal();

/// "open", "early", "ended" or "closed". The server decides: the room opens
/// 15 minutes before and locks 15 minutes after the scheduled end.
String sessionJoinState(Map<String, dynamic> appt) {
  final state = appt['join_state'] as String?;
  if (state != null) return state;
  final start = sessionStart(appt);
  if (start == null) return 'closed';
  final minutes = (appt['duration_minutes'] as num?)?.toInt() ?? 50;
  final now = DateTime.now();
  if (now.isBefore(start.subtract(const Duration(minutes: 15)))) return 'early';
  return now.isAfter(start.add(Duration(minutes: minutes + 15))) ? 'ended' : 'open';
}

/// A free session this professional has not answered yet. One whose time has
/// passed can no longer be accepted; a walk-in has no set time.
bool needsAnswer(Map<String, dynamic> appt) {
  if (appt['awaiting_professional'] != true) return false;
  // A walk-in is dated the minute it was sent, and waits an hour for an answer.
  final grace = Duration(hours: appt['kind'] == 'listening_request' ? 1 : 0);
  return sessionStart(appt)?.add(grace).isAfter(DateTime.now()) ?? false;
}

/// Still to come or happening now. A locked or finished session is past,
/// whatever its status says.
bool isUpcomingSession(Map<String, dynamic> appt) {
  final status = appt['status'];
  if (status != 'pending' && status != 'confirmed' && status != 'in_progress') return false;
  final state = sessionJoinState(appt);
  return state != 'ended' && state != 'closed';
}

int _daysUntil(DateTime start) {
  final now = DateTime.now();
  return DateTime.utc(start.year, start.month, start.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
}

/// "Today, 3:00 PM", "Tomorrow, 9:00 AM", "Fri 18 Dec, 9:00 AM".
String sessionWhen(DateTime start) {
  final day = switch (_daysUntil(start)) {
    0 => tr('Today'),
    1 => tr('Tomorrow'),
    _ => trDate('EEE d MMM', start),
  };
  return '$day, ${trDate('h:mm a', start)}';
}

/// "Now", "In 25 min", "In 3h 10m", "Tomorrow", "In 4 days".
String sessionCountdown(DateTime start) {
  final minutes = (start.difference(DateTime.now()).inSeconds / 60).ceil();
  if (minutes <= 0) return tr('Now');
  if (minutes < 60) return trx('In $minutes min', 'በ$minutes ደቂቃ ውስጥ');
  final days = _daysUntil(start);
  if (days == 0) {
    final h = minutes ~/ 60, m = minutes % 60;
    return m == 0 ? trx('In ${h}h', 'በ$h ሰዓት ውስጥ') : trx('In ${h}h ${m}m', 'በ$h ሰዓት $m ደቂቃ ውስጥ');
  }
  return days == 1 ? tr('Tomorrow') : trx('In $days days', 'በ$days ቀናት ውስጥ');
}

/// What kind of session, in full words.
String sessionFormat(Map<String, dynamic> appt) {
  final recipe = appt['recipe'];
  if (recipe is Map) return trx('Cooking · ${recipe['title']}', 'ምግብ ዝግጅት · ${recipe['title']}');
  if (appt['kind'] == 'listening_request') return tr('Walk-in');
  final child = (appt['dependent'] as Map?)?['name'];
  return switch (appt['care_format'] as String? ?? 'individual') {
    'couples' => tr('Couples session'),
    'family' => tr('Family session'),
    'child' || 'teen' when child != null => trx('Session for $child', 'ለ$child የሚደረግ ቆይታ'),
    'child' => tr('Child session'),
    'teen' => tr('Teen session'),
    _ => tr('One-to-one session'),
  };
}

String sessionMedium(Map<String, dynamic> appt) => switch (appt['session_type']) {
      'chat' => tr('Chat'),
      'audio' || 'voice' => tr('Voice'),
      _ => tr('Video'),
    };

/// The chip on a session that cannot be joined right now.
(String, Color) sessionStatus(Map<String, dynamic> appt) {
  final start = sessionStart(appt);
  if (isUpcomingSession(appt) && start != null) {
    return switch (appt['status']) {
      'pending' => (tr('Awaiting confirmation'), FriendColors.warning),
      'in_progress' => (tr('In progress'), FriendColors.live),
      _ => (sessionCountdown(start), FriendColors.success),
    };
  }
  if (appt['awaiting_professional'] == true) return (trx('Not answered', 'ምላሽ አልተሰጠም'), FriendColors.textSecondary);
  if (appt['status'] == 'cancelled' && appt['confirmed_at'] == null && appt['cancelled_by_professional'] == true) {
    return (tr('Declined'), FriendColors.textSecondary);
  }
  final refunded = (appt['refunded_cents'] as num?) ?? 0;
  if (appt['status'] == 'cancelled' && refunded > 0) {
    final money = formatMoney(refunded, appt['currency'] as String?);
    return (trx('Cancelled · $money refunded', 'ተሰርዟል · $money ተመልሷል'), FriendColors.error);
  }
  return switch (appt['status']) {
    'completed' => (tr('Completed'), FriendColors.textSecondary),
    'cancelled' => (tr('Cancelled'), FriendColors.error),
    'declined' => (tr('Declined'), FriendColors.textSecondary),
    'no_show' => (tr('No-show'), FriendColors.error),
    _ => (tr('Ended'), FriendColors.textSecondary),
  };
}
