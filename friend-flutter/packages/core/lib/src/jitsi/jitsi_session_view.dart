import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';

import '../theme/design_tokens.dart';
import '../ui/akilil_stitch_widgets.dart';
import '../ui/buddy.dart';
import '../util/i18n.dart';
import 'call_controls.dart';
import 'call_device.dart';
import 'call_engine_cache.dart';
import 'call_stage_script.dart';
import 'call_state.dart';
import 'jitsi_web_frame.dart';

/// How a room behaves. The server already bakes the matching Jitsi config
/// into the room URL (see `config/jitsi.php` → `modes`); the client adds
/// what only it can enforce: device permissions and its own chrome.
enum JitsiRoomMode {
  /// 1:1, couples or family session — everyone on camera.
  consult,

  /// Group therapy or a cooking class — tile view, members join muted.
  group,

  /// The person going live.
  broadcastHost,

  /// The audience of a live broadcast: watches and listens, never publishes.
  broadcastView;

  static JitsiRoomMode fromApi(String? value) => switch (value) {
    'group' => JitsiRoomMode.group,
    'broadcast_host' => JitsiRoomMode.broadcastHost,
    'broadcast_view' => JitsiRoomMode.broadcastView,
    _ => JitsiRoomMode.consult,
  };

  bool get canPublish => this != JitsiRoomMode.broadcastView;
  bool get isBroadcast => this == JitsiRoomMode.broadcastHost || this == JitsiRoomMode.broadcastView;
}

/// Opt-in for any host: `--dart-define=AKILIL_MEET_ALLOW_SELF_SIGNED=true`.
/// For local development only: it lets anybody on the network pose as the
/// video server. Release builds must use a real certificate.
const _allowSelfSigned = bool.fromEnvironment('AKILIL_MEET_ALLOW_SELF_SIGNED');

/// In-app Akilil Meet room (self-hosted).
///
/// The meeting page only shows the pictures (see call_stage_script.dart);
/// every button here is ours. Fills the whole screen: give it a Scaffold body
/// without a SafeArea, with `resizeToAvoidBottomInset: false`.
class JitsiSessionView extends StatefulWidget {
  const JitsiSessionView({
    super.key,
    required this.roomUrl,
    this.jwt,
    this.displayName,
    this.onLeave,
    this.onEnd,
    this.onEnded,
    this.isOver,
    this.onSos,
    this.mode = JitsiRoomMode.consult,
    this.showChrome = true,
    this.title,
    this.isHost = false,
    this.overlay,
  });

  final String roomUrl;
  final String? jwt;
  final String? displayName;

  /// Called once the room has really been left.
  final VoidCallback? onLeave;

  /// Hosts only: finish the session for everyone. When set, the red button
  /// offers "End session" next to "Leave for now".
  final VoidCallback? onEnd;

  /// The host closed the call for everyone. Without it, [onLeave] is used.
  final VoidCallback? onEnded;

  /// Asks our server whether the session has been closed. Checked while the
  /// call runs, so nobody waits in a room that is over.
  final Future<bool> Function()? isOver;
  final VoidCallback? onSos;

  /// Room behaviour — see [JitsiRoomMode].
  final JitsiRoomMode mode;

  /// The call buttons. Turn off when [overlay] supplies its own chrome, as
  /// the live room does.
  final bool showChrome;

  /// Shown at the top instead of the other person's name.
  final String? title;

  /// May mute others in a group.
  final bool isHost;

  /// Drawn above the video and below the loading / error states: comments,
  /// gift effects, a recipe panel.
  final Widget? overlay;

  /// Tests have no web page: draw this instead, and speak for the page by
  /// calling the function it is given.
  @visibleForTesting
  static Widget Function(void Function(List<dynamic> message) fromPage)? debugPage;

  @override
  State<JitsiSessionView> createState() => _JitsiSessionViewState();
}

class _JitsiSessionViewState extends State<JitsiSessionView> {
  InAppWebViewController? _controller;
  CallState _call = const CallState();
  String? _error;
  DateTime? _since;
  Timer? _hide;
  Timer? _slow;
  Timer? _toast;
  Timer? _overCheck;
  CallMessage? _latest;
  Set<String>? _knownMessages;
  var _ready = kIsWeb;
  var _takingLong = false;
  var _controls = true;
  var _chat = false;
  var _unread = 0;
  var _saver = false;
  var _asking = false;
  var _leaving = false;
  var _floating = false;
  var _blocked = false;
  var _retries = 0;
  var _wasIn = false;
  EdgeInsets _lastInsets = EdgeInsets.zero;

  bool get _consult => widget.mode == JitsiRoomMode.consult;

  /// The room's own host: the only place the in-app browser may go.
  String get _roomHost => Uri.tryParse(widget.roomUrl.trim())?.host ?? '';

  @override
  void initState() {
    super.initState();
    if (widget.isOver != null) _overCheck = Timer.periodic(const Duration(seconds: 12), (_) => _checkOver());
    if (kIsWeb) return;
    CallDevice.begin((floating) {
      if (mounted) setState(() => _floating = floating);
    });
    _prepare();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _slow?.cancel();
    _toast?.cancel();
    _overCheck?.cancel();
    if (!kIsWeb) CallDevice.end();
    // Closed some other way than the red button: still say goodbye.
    if (!_leaving) _js('akilil.leave()');
    super.dispose();
  }

  /// Ask for camera and microphone first, so the call never opens silent.
  Future<void> _prepare() async {
    if (widget.mode.canPublish) {
      try {
        final got = await [Permission.camera, Permission.microphone].request();
        _blocked = got.values.any((s) => !s.isGranted);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _ready = true);
    _watchForSlowStart();
  }

  void _watchForSlowStart() {
    _slow?.cancel();
    _takingLong = false;
    _slow = Timer(const Duration(seconds: 25), () {
      if (mounted && !_call.everJoined) setState(() => _takingLong = true);
    });
  }

  Uri _buildUri() {
    // The server builds the room address; use it as it is.
    final parsed = Uri.parse(widget.roomUrl.trim());
    final query = Map<String, String>.from(parsed.queryParameters);
    if (widget.jwt != null && widget.jwt!.isNotEmpty) {
      query['jwt'] = widget.jwt!;
    }

    final uri = parsed.replace(queryParameters: query.isEmpty ? null : query);

    final joinFlags = <String>[
      // Viewers never see the grid (it is hidden), so keep the host large.
      if (widget.mode.isBroadcast) 'config.disableTileView=true',
      'config.prejoinPageEnabled=false',
      // Never add enableLobby=false: Jitsi crashes on joining with it.
      'config.requireDisplayName=false',
      'config.startWithAudioMuted=false',
      'config.startWithVideoMuted=false',
      'config.disableDeepLinking=true',
      'config.enableWelcomePage=false',
      'config.subject="Akilil Meet"',
      'config.localSubject="Akilil Meet"',
      'interfaceConfig.APP_NAME="Akilil Meet"',
      'interfaceConfig.SHOW_JITSI_WATERMARK=false',
      'interfaceConfig.SHOW_WATERMARK_FOR_GUESTS=false',
      'interfaceConfig.SHOW_POWERED_BY=false',
      'interfaceConfig.MOBILE_APP_PROMO=false',
      'interfaceConfig.DEFAULT_LOGO_URL="images/akilil-logo.svg"',
    ];

    final existing = uri.fragment;
    final bits = <String>[if (existing.isNotEmpty) existing, ...joinFlags.where((f) => !existing.contains(f.split('=').first))];

    if (widget.displayName != null && widget.displayName!.isNotEmpty) {
      final safe = Uri.encodeComponent(widget.displayName!);
      bits.add('userInfo.displayName="$safe"');
    }

    return uri.replace(fragment: bits.join('&'));
  }

  // ---- Talking to the page ------------------------------------------------

  Future<void> _js(String code) async {
    try {
      await _controller?.evaluateJavascript(source: 'try { $code } catch (e) {}');
    } catch (_) {}
  }

  Future<bool> _sendChat(String text) async {
    if (JitsiSessionView.debugPage != null) return true;
    try {
      return await _controller?.evaluateJavascript(source: 'akilil.send(${jsonEncode(text)})') == true;
    } catch (_) {
      return false;
    }
  }

  void _onPage(List<dynamic> args) {
    if (!mounted || args.isEmpty) return;
    final data = args.length > 1 ? args[1] : null;
    switch (args.first) {
      case 'error':
        debugPrint('Call page: $data');
      case 'tap':
        _toggleControls();
      case 'state' when data is Map:
        _onState(CallState.fromPage(data));
    }
  }

  Future<void> _checkOver() async {
    final isOver = widget.isOver;
    if (isOver == null || _leaving) return;
    try {
      if (await isOver() && mounted) _finished();
    } catch (_) {
      // No answer: ask again later.
    }
  }

  /// Closed by the host: out we go, no waiting.
  void _finished() {
    if (_leaving) return;
    if (_asking) Navigator.of(context).pop();
    _leave(widget.onEnded ?? widget.onLeave);
  }

  void _onState(CallState next) {
    if (next.ended) return _finished();
    if (next.failed && !_leaving && _retries < 3) {
      // Dropped (tunnel, weak signal, busy phone): get back in by ourselves.
      _retries++;
      _restart();
      return;
    }
    if (next.people.isNotEmpty) _retries = 0;
    final before = _call;
    // Messages from before I came in are not news.
    final known = _knownMessages;
    if (next.joined) {
      if (known == null) {
        _knownMessages = {for (final m in next.messages) m.id};
      } else {
        for (final m in next.messages) {
          if (known.add(m.id) && !m.mine && !_chat) {
            _unread++;
            _latest = m;
            _toast?.cancel();
            _toast = Timer(const Duration(seconds: 5), () {
              if (mounted) setState(() => _latest = null);
            });
          }
        }
      }
      _slow?.cancel();
    }
    if (widget.mode.canPublish && next.joined && (!before.joined || before.people.length != next.people.length)) {
      CallDevice.voice();
    }
    if (before.people.isEmpty && next.people.isNotEmpty) {
      _since ??= DateTime.now();
      HapticFeedback.mediumImpact();
      _hideSoon();
    } else if (next.people.isEmpty && before.people.isNotEmpty) {
      _controls = true;
      _checkOver();
    }
    if (!before.joined && next.joined && widget.mode == JitsiRoomMode.broadcastHost) {
      // Nobody in the audience can unmute themselves.
      _js(
        'APP.store.dispatch({type:"REQUEST_ENABLE_AUDIO_MODERATION"});'
        'APP.store.dispatch({type:"REQUEST_ENABLE_VIDEO_MODERATION"})',
      );
    }
    setState(() => _call = next);
  }

  void _toggleControls() {
    if (_chat) {
      setState(() => _chat = false);
      _hideSoon();
      return;
    }
    setState(() => _controls = !_controls);
    _hideSoon();
  }

  /// Out of the way after a few seconds, but only once somebody is here.
  void _hideSoon() {
    _hide?.cancel();
    if (!_controls || MediaQuery.accessibleNavigationOf(context)) return;
    _hide = Timer(const Duration(seconds: 6), () {
      if (mounted && _call.people.isNotEmpty && !_chat && !_asking) setState(() => _controls = false);
    });
  }

  void _press(String code) {
    _js(code);
    _hideSoon();
  }

  void _openChat() => setState(() {
    _chat = true;
    _unread = 0;
    _latest = null;
  });

  // ---- Leaving --------------------------------------------------------------

  /// Leave button and Android back: ask first, unless only watching a
  /// broadcast or the room never opened.
  Future<void> _requestLeave() async {
    if (_asking || _leaving) return;
    if (_chat) {
      setState(() => _chat = false);
      return;
    }
    if (!_call.everJoined || widget.mode == JitsiRoomMode.broadcastView) return _leave(widget.onLeave);
    _asking = true;
    final choice = await showCallSheet<String>(
      context,
      title: widget.onEnd == null ? coreTrx('Leave this session?', 'ከቆይታው ይውጡ?') : coreTrx('Are you finished?', 'ጨርሰዋል?'),
      tiles: (ctx) => [
        if (widget.onEnd != null)
          CallSheetTile(
            icon: Icons.task_alt_rounded,
            color: const Color(0xFFFB7185),
            title: coreTrx('End session', 'ቆይታውን ጨርስ'),
            subtitle: coreTrx('Closes it for everyone and records your earnings.', 'ለሁሉም ይዘጋል፤ ገቢዎም ይመዘገባል።'),
            onTap: () => Navigator.pop(ctx, 'end'),
          ),
        CallSheetTile(
          icon: Icons.logout_rounded,
          title: widget.mode.isBroadcast ? coreTrx('Leave', 'ውጣ') : coreTrx('Leave for now', 'ለአሁን ውጣ'),
          subtitle: widget.mode.isBroadcast
              ? null
              : coreTrx('You can come back until the session closes.', 'ቆይታው እስኪዘጋ ድረስ መመለስ ይችላሉ።'),
          onTap: () => Navigator.pop(ctx, 'leave'),
        ),
        CallSheetTile(
          icon: Icons.videocam_rounded,
          title: coreTrx('Stay in the call', 'በጥሪው ላይ ቆይ'),
          onTap: () => Navigator.pop(ctx),
        ),
      ],
    );
    _asking = false;
    if (!mounted || choice == null) return;
    choice == 'end' ? await _leave(widget.onEnd, forEveryone: true) : await _leave(widget.onLeave);
  }

  /// Hang up properly before closing the page. Just closing it leaves a copy
  /// of this person in the room for a minute: the "double you" on coming back.
  Future<void> _leave(VoidCallback? then, {bool forEveryone = false}) async {
    if (_leaving) return;
    setState(() => _leaving = true);
    try {
      await _controller
          ?.callAsyncJavaScript(functionBody: 'return window.akilil ? await window.akilil.leave($forEveryone) : true;')
          .timeout(const Duration(milliseconds: 2500));
    } catch (_) {}
    if (mounted) then?.call();
  }

  void _restart() {
    setState(() {
      _error = null;
      _wasIn = _wasIn || _call.everJoined;
      _call = const CallState();
    });
    _watchForSlowStart();
    _controller?.loadUrl(urlRequest: URLRequest(url: WebUri('about:blank'))).then((_) {
      _controller?.loadUrl(urlRequest: URLRequest(url: WebUri(_buildUri().toString())));
    });
  }

  Future<void> _openMore() async {
    _asking = true;
    await showCallSheet<void>(
      context,
      tiles: (ctx) => [
        StatefulBuilder(
          builder: (ctx, refresh) => CallSheetTile(
            icon: Icons.data_saver_on_rounded,
            title: coreTrx('Save data', 'ዳታ ቆጥብ'),
            subtitle: coreTrx(
              'Smaller picture for weak internet. The voice stays clear.',
              'ለደካማ ኢንተርኔት አነስተኛ ምስል። ድምፁ ግልጽ ሆኖ ይቆያል።',
            ),
            trailing: Switch(value: _saver, onChanged: (v) => refresh(() => _setSaver(v))),
            onTap: () => refresh(() => _setSaver(!_saver)),
          ),
        ),
        if (_consult && _call.people.length == 1)
          CallSheetTile(
            icon: Icons.fit_screen_rounded,
            title: coreTrx('Fill or fit the picture', 'ምስሉን ሙላ ወይም አመጣጥን'),
            subtitle: coreTrx('You can also double-tap the video.', 'ቪዲዮውን ሁለቴ መንካትም ይችላሉ።'),
            onTap: () {
              Navigator.pop(ctx);
              _js('akilil.toggleFit()');
            },
          ),
        if (widget.mode == JitsiRoomMode.group) ...[
          CallSheetTile(
            icon: _call.hand ? Icons.do_not_touch_rounded : Icons.back_hand_rounded,
            title: _call.hand ? coreTrx('Lower hand', 'እጅ አውርድ') : coreTrx('Raise hand', 'እጅ አንሳ'),
            onTap: () {
              Navigator.pop(ctx);
              _js('akilil.hand(${!_call.hand})');
            },
          ),
          CallSheetTile(
            icon: Icons.groups_rounded,
            title: '${coreTrx('People', 'ሰዎች')} (${_call.people.length + 1})',
            onTap: () {
              Navigator.pop(ctx);
              Future<void>.delayed(Duration.zero, _openPeople);
            },
          ),
        ],
        CallSheetTile(
          icon: Icons.refresh_rounded,
          title: coreTrx('Reconnect', 'እንደገና አገናኝ'),
          subtitle: coreTrx('If the picture or sound is stuck.', 'ምስሉ ወይም ድምፁ ከቆመ።'),
          onTap: () async {
            Navigator.pop(ctx);
            await _js('akilil.leave()');
            await Future<void>.delayed(const Duration(milliseconds: 900));
            if (mounted) _restart();
          },
        ),
      ],
    );
    _asking = false;
    if (mounted) _hideSoon();
  }

  void _setSaver(bool on) {
    _saver = on;
    _js('akilil.saver($on)');
  }

  Future<void> _openPeople() async {
    _asking = true;
    await showCallSheet<void>(
      context,
      title: coreTrx('People', 'ሰዎች'),
      tiles: (ctx) => [
        for (final p in _call.people)
          CallSheetTile(
            icon: p.hand
                ? Icons.back_hand_rounded
                : p.muted
                ? Icons.mic_off_rounded
                : Icons.mic_rounded,
            title: p.name.isEmpty ? coreTrx('Guest', 'እንግዳ') : p.name,
            trailing: widget.isHost && !p.muted
                ? TextButton(
                    onPressed: () {
                      _js('akilil.muteOther("${p.id}")');
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      coreTrx('Mute', 'ድምፅ ዝጋ'),
                      style: friendFont(color: const Color(0xFF5FD4E1), fontWeight: FontWeight.w800),
                    ),
                  )
                : null,
          ),
        if (_call.people.isEmpty)
          CallSheetTile(icon: Icons.hourglass_empty_rounded, title: coreTrx('Nobody else is here yet.', 'እስካሁን ሌላ ሰው የለም።')),
      ],
    );
    _asking = false;
  }

  // ---- Drawing --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.onLeave == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestLeave();
      },
      // Light clock and battery on the dark call.
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
        child: Material(color: const Color(0xFF0E1213), child: kIsWeb ? _buildWeb() : _buildRoom()),
      ),
    );
  }

  /// "End session" was tapped once.
  var _sureToEnd = false;

  /// In a browser the meeting page is a sealed frame with its own buttons:
  /// ours go above it, never over it.
  Widget _buildWeb() {
    final frame = buildJitsiWebFrame(_buildUri().toString());
    if (!widget.showChrome) {
      return Stack(fit: StackFit.expand, children: [frame, if (widget.overlay != null) widget.overlay!]);
    }
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title ?? coreTr('Akilil Meet'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: friendFont(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
                if (widget.onSos != null) FriendSosChip(onTap: widget.onSos!),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    final end = widget.onEnd;
                    if (end == null) return widget.onLeave?.call();
                    // Ending is for everyone, so one stray tap is not enough.
                    // (A dialog cannot be tapped above the meeting's frame.)
                    if (_sureToEnd) return end();
                    setState(() => _sureToEnd = true);
                    Timer(const Duration(seconds: 5), () {
                      if (mounted) setState(() => _sureToEnd = false);
                    });
                  },
                  style: TextButton.styleFrom(foregroundColor: Colors.white, backgroundColor: FriendColors.live),
                  child: Text(widget.onEnd == null
                      ? coreTr('Leave')
                      : _sureToEnd
                      ? coreTrx('Tap again to end', 'ለመጨረስ እንደገና ይንኩ')
                      : coreTrx('End session', 'ቆይታውን ጨርስ')),
                ),
              ],
            ),
          ),
          Expanded(child: frame),
        ],
      ),
    );
  }

  Widget _buildRoom() {
    final padding = MediaQuery.paddingOf(context);
    final showBars = widget.showChrome && _controls && !_chat && !_floating;
    final hostBar = widget.mode == JitsiRoomMode.broadcastHost && !_floating;

    // Keep the small self view clear of whatever we are drawing.
    final insets = EdgeInsets.only(
      top: padding.top + (showBars ? callTopHeight : 0),
      bottom: padding.bottom + (showBars || hostBar ? callBarHeight : 8),
    );
    if (insets != _lastInsets) {
      _lastInsets = insets;
      _js('akilil.insets(${insets.top}, ${insets.bottom})');
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_ready) _buildPage(),
        if (widget.overlay != null && !_floating) Positioned.fill(child: widget.overlay!),
        if (hostBar && _call.joined)
          Positioned(
            left: 0,
            right: 0,
            bottom: padding.bottom,
            child: CallBar(children: _mediaButtons()),
          ),
        if (widget.showChrome && !_floating) ...[
          _bar(
            show: showBars,
            top: true,
            child: CallTopBar(title: _heading, state: _call, since: _since, onSos: widget.onSos),
          ),
          if (!_chat) _messages(padding, showBars),
          _bar(
            show: showBars,
            top: false,
            child: CallBar(
              children: [
                ..._mediaButtons(),
                CallButton(
                  icon: Icons.chat_bubble_rounded,
                  label: coreTrx('Chat', 'ውይይት'),
                  badge: _unread,
                  onTap: _call.joined ? _openChat : null,
                ),
                CallButton(icon: Icons.more_horiz_rounded, label: coreTrx('More', 'ተጨማሪ'), onTap: _openMore),
                CallButton(
                  icon: Icons.call_end_rounded,
                  label: widget.onEnd == null ? coreTrx('Leave', 'ውጣ') : coreTrx('End or leave', 'ጨርስ ወይም ውጣ'),
                  danger: true,
                  onTap: _requestLeave,
                ),
              ],
            ),
          ),
          if (_chat)
            CallChatPanel(
              messages: _call.messages,
              enabled: _call.joined,
              onClose: _toggleControls,
              onSend: _sendChat,
            ),
        ],
        if (!_floating) ?_curtain(),
      ],
    );
  }

  String get _heading {
    if (widget.title != null) return widget.title!;
    final names = [
      for (final p in _call.people)
        if (p.name.isNotEmpty) p.name,
    ];
    return switch (names.length) {
      0 => coreTrx('Private session', 'የግል ቆይታ'),
      1 => names.first,
      _ => '${names.first} +${names.length - 1}',
    };
  }

  List<Widget> _mediaButtons() => [
    CallButton(
      icon: _call.micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
      label: _call.micOn ? coreTrx('Mute microphone', 'ማይክ ዝጋ') : coreTrx('Turn microphone on', 'ማይክ ክፈት'),
      off: _call.joined && !_call.micOn,
      onTap: _call.joined ? () => _press('akilil.mic(${!_call.micOn})') : null,
    ),
    CallButton(
      icon: _call.camOn ? Icons.videocam_rounded : Icons.videocam_off_rounded,
      label: _call.camOn ? coreTrx('Turn camera off', 'ካሜራ ዝጋ') : coreTrx('Turn camera on', 'ካሜራ ክፈት'),
      off: _call.joined && !_call.camOn,
      onTap: _call.joined ? () => _press('akilil.cam(${!_call.camOn})') : null,
    ),
    CallButton(
      icon: Icons.cameraswitch_rounded,
      label: coreTrx('Switch camera', 'ካሜራ ቀይር'),
      onTap: _call.joined && _call.camOn ? () => _press('akilil.flip()') : null,
    ),
  ];

  Widget _bar({required bool show, required bool top, required Widget child}) => Align(
    alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
    child: IgnorePointer(
      ignoring: !show,
      child: ExcludeSemantics(
        excluding: !show,
        child: AnimatedSlide(
          offset: show ? Offset.zero : Offset(0, top ? -1.2 : 1.2),
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: show ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: SafeArea(top: top, bottom: !top, child: child),
          ),
        ),
      ),
    ),
  );

  Widget _waiting() => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
    decoration: BoxDecoration(color: const Color(0xCC141A1C), borderRadius: BorderRadius.circular(26)),
    child: Row(
      children: [
        const AkililBuddy(size: 58, mood: BuddyMood.wave),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _since == null
                    ? coreTrx("You're in. Waiting for the others.", 'ገብተዋል። ሌሎችን በመጠበቅ ላይ።')
                    : coreTrx('They left the call.', 'ከጥሪው ወጥተዋል።'),
                style: friendFont(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15, height: 1.25),
              ),
              const SizedBox(height: 2),
              Text(
                _since == null
                    ? coreTrx('Check how you look. The call starts by itself.', 'እንዴት እንደሚታዩ ያረጋግጡ። ጥሪው በራሱ ይጀምራል።')
                    : coreTrx('Stay here if they are coming back.', 'የሚመለሱ ከሆነ እዚህ ይቆዩ።'),
                style: friendFont(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 13, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// Everything the call has to say, stacked just above the buttons.
  Widget _messages(EdgeInsets padding, bool showBars) {
    final other = _call.people.length == 1 ? _call.people.first : null;
    final message = _latest;
    final notices = <Widget>[
      if (_call.everJoined && (_call.interrupted || !_call.joined))
        CallNotice(icon: Icons.wifi_off_rounded, text: coreTrx('Connection lost. Reconnecting…', 'ግንኙነት ተቋርጧል። እንደገና በመገናኘት ላይ…'))
      else if (_blocked && _call.joined)
        CallNotice(
          icon: Icons.no_photography_rounded,
          text: coreTrx('Camera or microphone is blocked.', 'ካሜራ ወይም ማይክሮፎን ታግዷል።'),
          action: coreTrx('Allow', 'ፍቀድ'),
          onTap: () async {
            setState(() => _blocked = false);
            await openAppSettings();
          },
        )
      else if (_call.joined && _call.micProblem)
        CallNotice(
          icon: Icons.mic_off_rounded,
          text: coreTrx("Your microphone gives no sound. They can't hear you.", 'ማይክሮፎንዎ ድምፅ አይሰጥም። ሊሰሙዎት አይችሉም።'),
          action: coreTrx('Fix', 'አስተካክል'),
          onTap: () => _js('akilil.fixMic()'),
        )
      else if (_consult && other != null && other.muted)
        CallNotice(icon: Icons.mic_off_rounded, text: trNameMuted(other.name)),
      if (message != null && !_chat)
        CallNotice(
          icon: Icons.chat_bubble_rounded,
          text: '${message.name.isEmpty ? '' : '${message.name}: '}${message.text}',
          onTap: _openChat,
        ),
    ];
    if (_call.joined && _call.people.isEmpty) notices.add(_waiting());
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      bottom: padding.bottom + (showBars ? callBarHeight : 16),
      left: 12,
      right: 12,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            key: const ValueKey('call-messages'),
            mainAxisSize: MainAxisSize.min,
            children: [for (final n in notices) Padding(padding: const EdgeInsets.only(bottom: 10), child: n)],
          ),
        ),
      ),
    );
  }

  static String trNameMuted(String name) =>
      name.isEmpty ? coreTrx('They are muted', 'ድምፃቸው ተዘግቷል') : coreTrx('$name is muted', 'የ$name ድምፅ ተዘግቷል');

  Widget? _curtain() {
    final leave = TextButton(
      onPressed: () => _leave(widget.onLeave),
      child: Text(
        coreTr('Leave'),
        style: friendFont(color: Colors.white70, fontWeight: FontWeight.w800, fontSize: 15),
      ),
    );
    final retry = FilledButton(onPressed: _restart, child: Text(coreTr('Try again')));
    if (_leaving) {
      return CallCurtain(title: coreTrx('Leaving the call…', 'ከጥሪው በመውጣት ላይ…'));
    }
    if (_error != null || _call.failed) {
      return CallCurtain(
        busy: false,
        mood: BuddyMood.worried,
        title: coreTrx("We couldn't connect the call", 'ጥሪውን ማገናኘት አልቻልንም'),
        text: coreTrx(
          'Check your internet, then try again. Your session is still open.',
          'ኢንተርኔትዎን ያረጋግጡና እንደገና ይሞክሩ። ቆይታዎ አሁንም ክፍት ነው።',
        ),
        actions: [retry, leave],
      );
    }
    if (!_call.everJoined) {
      return CallCurtain(
        title: _wasIn
            ? coreTrx('Reconnecting you…', 'እንደገና በማገናኘት ላይ…')
            : coreTrx('Connecting you…', 'በማገናኘት ላይ…'),
        text: _takingLong
            ? coreTrx('Your internet looks slow. Still trying.', 'ኢንተርኔትዎ ዘገምተኛ ይመስላል። አሁንም እየሞከርን ነው።')
            : coreTrx('A private room, just for your session.', 'ለቆይታዎ ብቻ የተዘጋጀ የግል ክፍል።'),
        actions: [if (_takingLong) retry, leave],
      );
    }
    return null;
  }

  Widget _buildPage() {
    final fake = JitsiSessionView.debugPage;
    if (fake != null) return fake(_onPage);
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_buildUri().toString())),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: callStageScript(mode: widget.mode.name, dataSaver: false),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        ),
      ]),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        mediaPlaybackRequiresUserGesture: false,
        allowsInlineMediaPlayback: true,
        iframeAllow: 'camera; microphone; display-capture; autoplay; fullscreen',
        iframeAllowFullscreen: true,
        allowsBackForwardNavigationGestures: false,
        supportZoom: false,
        transparentBackground: true,
        useShouldOverrideUrlLoading: true,
        useShouldInterceptRequest: true,
        // A tap must not flash or select anything on the picture.
        disableContextMenu: true,
        verticalScrollBarEnabled: false,
        horizontalScrollBarEnabled: false,
        overScrollMode: OverScrollMode.NEVER,
      ),
      onWebViewCreated: (controller) {
        // Never in a normal build: lets a developer look inside the call page.
        if (const bool.fromEnvironment('AKILIL_INSPECT')) {
          InAppWebViewController.setWebContentsDebuggingEnabled(true);
        }
        _controller = controller;
        controller.addJavaScriptHandler(handlerName: 'akililCall', callback: _onPage);
      },
      shouldInterceptRequest: (_, request) => packedCallEngine(request.url, _roomHost),
      onLoadStop: (_, __) async {
        if (_lastInsets != EdgeInsets.zero) {
          await _js('akilil.insets(${_lastInsets.top}, ${_lastInsets.bottom})');
        }
        if (_saver) await _js('akilil.saver(true)');
      },
      onReceivedError: (_, request, error) {
        // A missing sound or font must not end the call.
        if (!mounted || request.isForMainFrame == false || _leaving) return;
        setState(() => _error = error.description);
      },
      onPermissionRequest: (controller, request) async {
        // The audience of a broadcast never gets camera or microphone.
        return PermissionResponse(
          resources: widget.mode.canPublish ? request.resources : const [],
          action: widget.mode.canPublish ? PermissionResponseAction.GRANT : PermissionResponseAction.DENY,
        );
      },
      onReceivedServerTrustAuthRequest: !_allowSelfSigned
          ? null
          : (controller, challenge) async => ServerTrustAuthResponse(
              action: challenge.protectionSpace.host == _roomHost
                  ? ServerTrustAuthResponseAction.PROCEED
                  : ServerTrustAuthResponseAction.CANCEL,
            ),
      shouldOverrideUrlLoading: (controller, action) async {
        final host = action.request.url?.host ?? '';
        // Block deep-links out to public meet / app stores.
        return host == _roomHost || host.isEmpty ? NavigationActionPolicy.ALLOW : NavigationActionPolicy.CANCEL;
      },
    );
  }
}
