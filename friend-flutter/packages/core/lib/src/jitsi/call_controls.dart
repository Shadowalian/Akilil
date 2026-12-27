import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../theme/design_tokens.dart';
import '../ui/akilil_stitch_widgets.dart';
import '../ui/buddy.dart';
import '../ui/playful.dart';
import '../util/i18n.dart';
import 'call_state.dart';

const _glass = Color(0xCC141A1C);
const _panel = Color(0xFF182022);

/// Height the controls take up, without the phone's own bottom edge.
const callBarHeight = 96.0;
const callTopHeight = 60.0;

/// Name, time and signal at the top left; SOS at the top right.
class CallTopBar extends StatelessWidget {
  const CallTopBar({super.key, required this.title, required this.state, this.since, this.onSos});

  final String title;
  final CallState state;
  final DateTime? since;
  final VoidCallback? onSos;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(FriendRadii.pill)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Signal(quality: state.interrupted ? 0 : state.quality),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: friendFont(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14, height: 1.2),
                          ),
                          if (since != null) _Clock(since: since!),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (onSos != null) ...[const SizedBox(width: 10), FriendSosChip(onTap: onSos!)],
        ],
      ),
    );
  }
}

class _Clock extends StatefulWidget {
  const _Clock({required this.since});
  final DateTime since;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late final Timer _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _t;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = DateTime.now().difference(widget.since);
    String two(int n) => n.toString().padLeft(2, '0');
    final text = '${d.inHours > 0 ? '${d.inHours}:' : ''}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return Text(
      text,
      style: friendFont(
        color: Colors.white70,
        fontWeight: FontWeight.w700,
        fontSize: 12,
        height: 1.2,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _Signal extends StatelessWidget {
  const _Signal({required this.quality});
  final int quality;

  @override
  Widget build(BuildContext context) {
    final bars = quality < 0 || quality >= 60
        ? 3
        : quality >= 30
        ? 2
        : 1;
    final color = switch (bars) {
      3 => const Color(0xFF4ADE80),
      2 => FriendColors.accent,
      _ => const Color(0xFFFB7185),
    };
    return Semantics(
      label: switch (bars) {
        3 => coreTrx('Good connection', 'ጥሩ ግንኙነት'),
        2 => coreTrx('Fair connection', 'መካከለኛ ግንኙነት'),
        _ => coreTrx('Weak connection', 'ደካማ ግንኙነት'),
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 4,
              height: 6.0 + i * 5,
              margin: const EdgeInsets.only(right: 2),
              decoration: BoxDecoration(color: i < bars ? color : Colors.white24, borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    );
  }
}

/// The one row of call buttons.
class CallBar extends StatelessWidget {
  const CallBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Center(
        heightFactor: 1,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(32)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final c in children) Flexible(child: c)],
          ),
        ),
      ),
    );
  }
}

class CallButton extends StatelessWidget {
  const CallButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.off = false,
    this.danger = false,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// Microphone or camera switched off: shown inverted.
  final bool off;
  final bool danger;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final bg = danger
        ? FriendColors.live
        : off
        ? Colors.white
        : const Color(0x33FFFFFF);
    final fg = off ? const Color(0xFF141A1C) : Colors.white;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 54, maxHeight: 54),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  Material(
                    color: bg,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onTap == null
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onTap!();
                            },
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 160),
                        child: Icon(icon, key: ValueKey(icon), color: onTap == null ? fg.withValues(alpha: .4) : fg, size: 24),
                      ),
                    ),
                  ),
                  if (badge > 0)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: IgnorePointer(
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: FriendColors.orange, borderRadius: BorderRadius.circular(10)),
                          child: Text(
                            badge > 9 ? '9+' : '$badge',
                            textScaler: TextScaler.noScaling,
                            style: friendFont(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11, height: 1),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen "one moment" and "something went wrong" states.
class CallCurtain extends StatelessWidget {
  const CallCurtain({
    super.key,
    required this.title,
    this.text,
    this.mood = BuddyMood.wave,
    this.busy = true,
    this.actions = const [],
  });

  final String title;
  final String? text;
  final BuddyMood mood;
  final bool busy;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0E1213),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AkililBuddy(size: 116, mood: mood),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: friendFont(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 21, height: 1.25),
                ),
                if (text != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    text!,
                    textAlign: TextAlign.center,
                    style: friendFont(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 15, height: 1.4),
                  ),
                ],
                if (busy) ...[const SizedBox(height: 26), const FriendLoader()],
                if (actions.isNotEmpty) const SizedBox(height: 24),
                for (final a in actions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox(width: double.infinity, child: a),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A short notice floating over the picture.
class CallNotice extends StatelessWidget {
  const CallNotice({super.key, required this.icon, required this.text, this.action, this.onTap});

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _glass,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: FriendColors.accent, size: 20),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  text,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: friendFont(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14, height: 1.3),
                ),
              ),
              if (action != null) ...[
                const SizedBox(width: 10),
                Text(
                  action!,
                  style: friendFont(color: const Color(0xFF5FD4E1), fontWeight: FontWeight.w900, fontSize: 14),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Chat during the call. Covers the lower part of the screen; the call
/// buttons are hidden while it is open, so nothing sits on top of anything.
class CallChatPanel extends StatefulWidget {
  const CallChatPanel({super.key, required this.messages, required this.onSend, required this.onClose, this.enabled = true});

  final List<CallMessage> messages;

  /// True once the message is on its way.
  final Future<bool> Function(String text) onSend;
  final VoidCallback onClose;
  final bool enabled;

  @override
  State<CallChatPanel> createState() => _CallChatPanelState();
}

class _CallChatPanelState extends State<CallChatPanel> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool _failed = false;

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || !widget.enabled) return;
    _text.clear();
    final sent = await widget.onSend(text);
    if (!mounted) return;
    setState(() => _failed = !sent);
    // Not sent: give the words back, unless they are already writing more.
    if (!sent && _text.text.isEmpty) _text.text = text;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.messages.reversed.toList();
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: LayoutBuilder(
        builder: (context, box) => Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: media.viewInsets.bottom > 0 ? box.maxHeight - media.padding.top - 8 : box.maxHeight * 0.62,
            constraints: const BoxConstraints(maxWidth: 620),
            decoration: const BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            coreTrx('Chat', 'ውይይት'),
                            style: friendFont(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19),
                          ),
                        ),
                        IconButton(
                          onPressed: widget.onClose,
                          tooltip: coreTrx('Close chat', 'ውይይቱን ዝጋ'),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 30),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: items.isEmpty
                        ? Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                coreTrx(
                                  'No messages yet. Messages here disappear when the session ends.',
                                  'እስካሁን መልእክት የለም። እዚህ ያሉ መልእክቶች ቆይታው ሲያበቃ ይጠፋሉ።',
                                ),
                                textAlign: TextAlign.center,
                                style: friendFont(color: Colors.white60, fontWeight: FontWeight.w600, fontSize: 14, height: 1.4),
                              ),
                            ),
                          )
                        : ListView.builder(
                            reverse: true,
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            itemCount: items.length,
                            itemBuilder: (_, i) => _Bubble(items[i]),
                          ),
                  ),
                  if (_failed)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        coreTrx("Not sent. Tap send to try again.", 'አልተላከም። እንደገና ለመሞከር ላክ የሚለውን ይንኩ።'),
                        style: friendFont(color: const Color(0xFFFB7185), fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 10, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _text,
                              minLines: 1,
                              maxLines: 4,
                              maxLength: 1000,
                              textCapitalization: TextCapitalization.sentences,
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.send,
                              // Not onSubmitted: that would close the keyboard after every message.
                              onEditingComplete: _send,
                              style: friendFont(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                              cursorColor: FriendColors.aqua,
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: coreTrx('Write a message', 'መልእክት ይጻፉ'),
                                hintStyle: friendFont(color: Colors.white54, fontWeight: FontWeight.w600, fontSize: 15),
                                filled: true,
                                fillColor: const Color(0xFF263134),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: BorderSide.none,
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  borderSide: const BorderSide(color: FriendColors.aqua, width: 2),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            onPressed: widget.enabled ? _send : null,
                            tooltip: coreTrx('Send', 'ላክ'),
                            style: IconButton.styleFrom(
                              backgroundColor: FriendColors.orange,
                              foregroundColor: Colors.white,
                              fixedSize: const Size(48, 48),
                            ),
                            icon: const Icon(Icons.send_rounded, size: 22),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.m);
  final CallMessage m;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.76),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
        decoration: BoxDecoration(
          color: m.mine ? FriendColors.aquaDeep : const Color(0xFF263134),
          borderRadius: BorderRadius.circular(
            20,
          ).copyWith(bottomRight: m.mine ? const Radius.circular(6) : null, bottomLeft: m.mine ? null : const Radius.circular(6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              m.text,
              style: friendFont(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15, height: 1.35),
            ),
            const SizedBox(height: 2),
            Text(
              [if (!m.mine && m.name.isNotEmpty) m.name, DateFormat('h:mm a').format(m.at)].join(' · '),
              style: friendFont(color: Colors.white60, fontWeight: FontWeight.w600, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// One choice in the call's bottom sheets.
class CallSheetTile extends StatelessWidget {
  const CallSheetTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.color = Colors.white,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color color;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 3),
    leading: Icon(icon, color: color, size: 26),
    title: Text(
      title,
      style: friendFont(color: color, fontWeight: FontWeight.w800, fontSize: 16),
    ),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: friendFont(color: Colors.white60, fontWeight: FontWeight.w600, fontSize: 13, height: 1.3),
          ),
    trailing: trailing,
  );
}

Future<T?> showCallSheet<T>(BuildContext context, {String? title, required List<Widget> Function(BuildContext) tiles}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: _panel,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 620),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                child: Text(
                  title,
                  style: friendFont(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20),
                ),
              ),
            ...tiles(ctx),
          ],
        ),
      ),
    ),
  );
}
