/// When a session can be joined. The server decides (`join_state`); this
/// mirrors its rule for older responses: the room opens 15 minutes before
/// the start and locks 15 minutes after the scheduled end.
enum JoinState { open, early, ended, closed }

const _opensBefore = Duration(minutes: 15);
const _closesAfter = Duration(minutes: 15);

/// A free session is only a request until the professional accepts it.
bool awaitsProfessional(Map<String, dynamic> appt) => appt['awaiting_professional'] == true;

JoinState joinStateOf(Map<String, dynamic> appt) {
  switch (appt['join_state']) {
    case 'open':
      return JoinState.open;
    case 'early':
      return JoinState.early;
    case 'ended':
      return JoinState.ended;
    case 'closed':
      return JoinState.closed;
  }
  final status = appt['status'] as String? ?? 'pending';
  if (!const {'pending', 'confirmed', 'in_progress'}.contains(status)) return JoinState.closed;
  if (appt['kind'] == 'listening_request' && status == 'pending') return JoinState.closed;
  final start = DateTime.tryParse(appt['scheduled_at'] as String? ?? '');
  if (start == null) return JoinState.open;
  final minutes = (appt['duration_minutes'] as num?)?.toInt() ?? 50;
  final now = DateTime.now();
  if (now.isBefore(start.subtract(_opensBefore))) return JoinState.early;
  if (now.isAfter(start.add(Duration(minutes: minutes)).add(_closesAfter))) return JoinState.ended;
  return JoinState.open;
}

/// When the room opens, for "Opens at 9:45 AM".
DateTime? joinOpensAt(Map<String, dynamic> appt) {
  final fromServer = DateTime.tryParse(appt['join_opens_at'] as String? ?? '');
  if (fromServer != null) return fromServer;
  return DateTime.tryParse(appt['scheduled_at'] as String? ?? '')?.subtract(_opensBefore);
}
