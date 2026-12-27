class CallPerson {
  const CallPerson({required this.id, required this.name, required this.muted, required this.hand});

  final String id;
  final String name;
  final bool muted;
  final bool hand;
}

class CallMessage {
  const CallMessage({required this.id, required this.mine, required this.name, required this.text, required this.at});

  final String id;
  final bool mine;
  final String name;
  final String text;
  final DateTime at;
}

/// What the call page last told us (see call_stage_script.dart).
class CallState {
  const CallState({
    this.joined = false,
    this.everJoined = false,
    this.interrupted = false,
    this.failed = false,
    this.micOn = false,
    this.camOn = false,
    this.hand = false,
    this.quality = -1,
    this.micProblem = false,
    this.ended = false,
    this.people = const [],
    this.messages = const [],
  });

  factory CallState.fromPage(Map<dynamic, dynamic> d) => CallState(
    joined: d['joined'] == true,
    everJoined: d['everJoined'] == true,
    interrupted: d['interrupted'] == true,
    failed: d['failed'] == true,
    micOn: d['micOn'] == true,
    camOn: d['camOn'] == true,
    hand: d['hand'] == true,
    quality: (d['quality'] as num?)?.toInt() ?? -1,
    micProblem: d['micProblem'] == true,
    ended: d['ended'] == true,
    people: [
      for (final p in (d['people'] as List? ?? const []).whereType<Map>())
        CallPerson(id: '${p['id']}', name: '${p['name'] ?? ''}', muted: p['muted'] == true, hand: p['hand'] == true),
    ],
    messages: [
      for (final m in (d['messages'] as List? ?? const []).whereType<Map>())
        CallMessage(
          id: '${m['id']}',
          mine: m['mine'] == true,
          name: '${m['name'] ?? ''}',
          text: '${m['text'] ?? ''}',
          at: DateTime.fromMillisecondsSinceEpoch((m['at'] as num?)?.toInt() ?? 0),
        ),
    ],
  );

  final bool joined;
  final bool everJoined;
  final bool interrupted;
  final bool failed;
  final bool micOn;
  final bool camOn;
  final bool hand;

  /// The microphone is on, but no sound at all comes from it.
  final bool micProblem;

  /// The host closed the call for everyone.
  final bool ended;

  /// 0–100, or -1 before the first measurement.
  final int quality;
  final List<CallPerson> people;
  final List<CallMessage> messages;
}
