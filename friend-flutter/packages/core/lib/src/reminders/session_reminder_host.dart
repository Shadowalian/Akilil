import 'dart:async';

import 'package:flutter/material.dart';

import '../state/keep_fresh.dart';
import '../theme/design_tokens.dart';
import '../util/i18n.dart';
import '../util/local_time.dart';
import 'push_notices.dart';
import 'session_reminders.dart';

/// Wraps an app: keeps the phone's session reminders up to date and, while a
/// session is open, shows a "Join now" strip above every page. The strip
/// pushes the page down, so it never covers a button.
class SessionReminderHost extends StatefulWidget {
  const SessionReminderHost({
    super.key,
    required this.signedIn,
    required this.inCall,
    this.moves,
    required this.load,
    required this.onJoin,
    this.registerDevice,
    this.onNotice,
    required this.child,
  });

  /// Tells the server where to send this phone's notices.
  final Future<void> Function(Map<String, dynamic> device)? registerDevice;

  /// A tapped notice: its `type` and ids.
  final void Function(Map<String, dynamic> data)? onNotice;

  final bool signedIn;

  /// On the call screen already.
  final bool Function() inCall;

  /// Speaks up when another page opens, so the strip goes away as soon as the
  /// call is on screen.
  final Listenable? moves;
  final Future<List<UpcomingSession>> Function() load;
  final void Function(int sessionId) onJoin;
  final Widget child;

  @override
  State<SessionReminderHost> createState() => _SessionReminderHostState();
}

class _SessionReminderHostState extends State<SessionReminderHost> with WidgetsBindingObserver {
  Timer? _timer;
  List<UpcomingSession> _sessions = const [];
  final _dismissed = <int>{};
  var _loading = false;
  var _again = false;
  var _late = false;
  var _ticks = 0;

  /// What the last answer said, to notice when the other side accepts, moves
  /// or ends a session.
  String? _seen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // A session just ended or booked here, or a notice about one: look now,
    // not at the next minute.
    Freshness.instance.saved.addListener(_lookNow);
    PushNotices.instance.arrived.addListener(_lookNow);
    widget.moves?.addListener(_moved);
    if (widget.signedIn) _begin();
  }

  /// After the frame: pages also change while one is being drawn.
  void _moved() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _sessions.isNotEmpty) setState(() {});
  });

  void _lookNow() {
    if (mounted && widget.signedIn) _refresh();
  }

  @override
  void didUpdateWidget(SessionReminderHost old) {
    super.didUpdateWidget(old);
    if (widget.moves != old.moves) {
      old.moves?.removeListener(_moved);
      widget.moves?.addListener(_moved);
    }
    if (widget.signedIn == old.signedIn) return;
    widget.signedIn ? _begin() : _stop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Freshness.instance.saved.removeListener(_lookNow);
    PushNotices.instance.arrived.removeListener(_lookNow);
    widget.moves?.removeListener(_moved);
    _timer?.cancel();
    SessionReminders.instance.onJoin = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.signedIn) _refresh();
  }

  void _begin() {
    // After this frame: a tap that opened the app may navigate straight away.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.signedIn) SessionReminders.instance.onJoin = (id) => widget.onJoin(id);
    });
    final register = widget.registerDevice;
    if (register != null) {
      PushNotices.instance.start(
        register: register,
        // After the frame, so a tap that opened the app finds the router ready.
        onOpen: (data) => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.signedIn) widget.onNotice?.call(data);
        }),
      );
    }
    _timer?.cancel();
    // Every 15 s look at the clock; every minute ask the server. Twice as
    // often where no notice can reach us (browser, notifications off).
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (++_ticks % (PushNotices.instance.active ? 4 : 2) == 0) _refresh();
      if (mounted && _sessions.isNotEmpty) setState(() {});
    });
    _refresh();
  }

  void _stop() {
    _timer?.cancel();
    _sessions = const [];
    _seen = null;
    _dismissed.clear();
    PushNotices.instance.stop();
    SessionReminders.instance.onJoin = null;
    SessionReminders.instance.clear();
  }

  Future<void> _refresh() async {
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      final list = await widget.load();
      if (!mounted || !widget.signedIn) return;
      setState(() => _sessions = list);
      final seen = [for (final s in list) '${s.id} ${s.status} ${s.startsAt}'].join('|');
      final news = _seen != null && _seen != seen;
      _seen = seen;
      // The pages must say the same as the strip above them.
      if (news) Freshness.instance.refresh();
      // The server reminds a phone it can reach; doing both would ring twice.
      await SessionReminders.instance.sync(PushNotices.instance.active ? const [] : list);
      final late = SessionReminders.instance.mayBeLate;
      if (mounted && late != _late) setState(() => _late = late);
    } catch (_) {
      // Offline: keep what is planned.
    } finally {
      _loading = false;
      if (_again) {
        _again = false;
        if (mounted && widget.signedIn) unawaited(_refresh());
      }
    }
  }

  UpcomingSession? get _open {
    if (!widget.signedIn || widget.inCall()) return null;
    final now = DateTime.now().toUtc();
    for (final s in _sessions) {
      if (s.isOpen(now) && !_dismissed.contains(s.id)) return s;
    }
    return null;
  }

  /// Newer Android phones delay reminders unless the person allows alarms.
  bool get _askForAlarms {
    if (!_late || !widget.signedIn || widget.inCall()) return false;
    final now = DateTime.now().toUtc();
    return _sessions.any((s) => s.startsAt.isAfter(now) && s.startsAt.difference(now) < const Duration(days: 2));
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    final alarms = open == null && _askForAlarms;
    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: alarms
              ? _Strip.alarms(
                  onJoin: () {
                    setState(() => _late = false);
                    SessionReminders.instance.allowOnTime();
                  },
                  onDismiss: () {
                    SessionReminders.instance.lateIsFine();
                    setState(() => _late = false);
                  },
                )
              : open == null
              ? const SizedBox(width: double.infinity)
              : _Strip(
                  session: open,
                  onJoin: () => widget.onJoin(open.id),
                  onDismiss: () => setState(() => _dismissed.add(open.id)),
                ),
        ),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: open != null || alarms, child: widget.child),
        ),
      ],
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({required UpcomingSession this.session, required this.onJoin, required this.onDismiss});

  const _Strip.alarms({required this.onJoin, required this.onDismiss}) : session = null;

  final UpcomingSession? session;
  final VoidCallback onJoin;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final session = this.session;
    if (session == null) {
      return _layout(
        icon: Icons.alarm_rounded,
        title: coreTrx('Get session reminders on time', 'የቆይታ ማስታወሻ በሰዓቱ ያግኙ'),
        detail: coreTrx('Allow alarms for Akilil.', 'ለአኪሊል ማንቂያ ይፍቀዱ።'),
        button: coreTrx('Allow', 'ፍቀድ'),
      );
    }
    final started = !DateTime.now().toUtc().isBefore(session.startsAt);
    final local = session.startsAt.toLocal();
    final at = time12(local.hour, local.minute);
    final who = session.withName;
    return _layout(
      icon: Icons.videocam_rounded,
      title: started
          ? coreTrx('Your session has started', 'ቆይታዎ ጀምሯል')
          : coreTrx('Your session starts at $at', 'ቆይታዎ በ$at ይጀምራል'),
      detail: who.isEmpty ? '' : coreTrx('with $who', 'ከ$who ጋር'),
      button: coreTrx('Join now', 'ይቀላቀሉ'),
    );
  }

  Widget _layout({required IconData icon, required String title, required String detail, required String button}) {
    return Material(
      color: FriendColors.aquaDeep,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
          child: Row(
            children: [
              Icon(icon, color: Colors.white, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: friendFont(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14, height: 1.2),
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: friendFont(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13, height: 1.3),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onJoin,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: FriendColors.aquaDeep,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Text(
                  button,
                  style: friendFont(color: FriendColors.aquaDeep, fontWeight: FontWeight.w900, fontSize: 14),
                ),
              ),
              // No Tooltip: this strip sits above the app's Overlay.
              Semantics(
                label: coreTrx('Hide', 'ደብቅ'),
                child: IconButton(
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
