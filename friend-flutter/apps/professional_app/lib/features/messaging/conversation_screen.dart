import 'package:friend_professional/l10n/tr.dart';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:core/core.dart';

import '../auth/auth_controller.dart';

/// One private conversation. Looks for new messages every 5 seconds while open.
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  /// Newest first, as the server sends them.
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _failed = false;
  bool _sending = false;

  /// Kept until the message is through: trying again must not send it twice.
  String? _outgoingId;
  Timer? _poll;

  /// Where the messages before the oldest one shown start; null when there are none.
  String? _older;
  bool _loadingOlder = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _loadOlder();
    });
    // New replies show up while the thread is open and the app is in front.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      final life = WidgetsBinding.instance.lifecycleState;
      if (life == null || life == AppLifecycleState.resumed) _refresh();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final before = _messages.firstOrNull?['id'];
    try {
      final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
            '/conversations/${widget.conversationId}/messages',
            // Once the thread is here, only ask for what is new.
            queryParameters: {'per_page': 50, 'after': ?before},
          );
      if (!mounted) return;
      setState(() {
        if (before == null) _older = res.data?['next_cursor'] as String?;
        _merge(((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>());
        _loading = _failed = false;
      });
      // Reading them here takes them off the unread count.
      if (_messages.firstOrNull?['id'] != before) ref.read(messageInboxProvider.notifier).load();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = _messages.isEmpty;
      });
    }
  }

  Future<void> _loadOlder() async {
    if (_older == null || _loadingOlder) return;
    _loadingOlder = true;
    try {
      final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
            '/conversations/${widget.conversationId}/messages',
            queryParameters: {'per_page': 50, 'cursor': _older},
          );
      if (!mounted) return;
      setState(() {
        _older = res.data?['next_cursor'] as String?;
        _merge(((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>());
      });
    } on DioException {
      // Scrolling again tries again.
    } finally {
      _loadingOlder = false;
    }
  }

  void _merge(List<Map<String, dynamic>> incoming) {
    final byId = {for (final m in [..._messages, ...incoming]) m['id'] as int: m};
    _messages = byId.values.toList()..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final res = await ref.read(dioProvider).post<Map<String, dynamic>>(
        '/conversations/${widget.conversationId}/messages',
        data: {
          'message_type': 'text',
          'content': text,
          'client_uuid': _outgoingId ??= newMessageId(),
        },
      );
      if (!mounted) return;
      final sent = (res.data?['data'] as Map<String, dynamic>?) ?? res.data;
      setState(() {
        if (sent?['id'] is int) _merge([sent!]);
      });
      _outgoingId = null;
      _input.clear();
      ref.read(messageInboxProvider.notifier).load();
      if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    } catch (e) {
      if (!mounted) return;
      final fallback = trx("Couldn't send. Try again.", 'መላክ አልተቻለም። እንደገና ይሞክሩ።');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is DioException && e.response != null ? apiErrorMessage(e.response?.data, fallback) : fallback)),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final me = ref.watch(currentUserProvider)?.id;
    bool mine(Map<String, dynamic> m) => (m['sender'] as Map?)?['id'] == me;
    final thread = (ref.watch(messageInboxProvider).valueOrNull ?? const <Map<String, dynamic>>[])
        .where((c) => '${c['id']}' == widget.conversationId)
        .firstOrNull;
    final sender = _messages.where((m) => !mine(m)).map((m) => (m['sender'] as Map?)?['name'] as String?).nonNulls.firstOrNull;
    final other = thread == null ? sender : conversationName(thread, me, fallback: sender ?? tr('Conversation'));

    return Scaffold(
      appBar: AppBar(
        leading: const FriendBackButton(),
        titleSpacing: 4,
        title: Row(
          children: [
            if (other != null) ...[FriendAvatar(initials: personInitial(other), size: 40), const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(other ?? tr('Conversation'), style: theme.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text(tr('Private, between the two of you.'), style: theme.labelSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
        shape: const Border(bottom: BorderSide(color: FriendColors.border, width: 2)),
      ),
      body: FriendContentWidth(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const FriendLoader()
                  : _messages.isEmpty
                      ? SingleChildScrollView(
                          child: _failed
                              ? FriendEmptyState(
                                  icon: Icons.cloud_off_outlined,
                                  title: trx("Couldn't load messages", 'መልዕክቶችን መጫን አልተቻለም'),
                                  ctaLabel: tr('Try again'),
                                  onCta: _refresh,
                                )
                              : FriendEmptyState(
                                  icon: Icons.chat_bubble_outline,
                                  title: tr('Say hi'),
                                  message: tr('Start the conversation.'),
                                ),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 16, FriendLayout.horizontal, 12),
                          itemCount: _messages.length,
                          itemBuilder: (context, i) => _MessageBubble(
                            key: ValueKey(_messages[i]['id']),
                            msg: _messages[i],
                            fromMe: mine(_messages[i]),
                          ),
                        ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 8, FriendLayout.horizontal, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 4000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(hintText: tr('Type a message'), counterText: ''),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FriendChunky(
                      onTap: _sending ? null : _send,
                      semanticLabel: trx('Send', 'ላክ'),
                      raised: true,
                      radius: 18,
                      color: FriendColors.primary,
                      border: null,
                      child: SizedBox(
                        width: 54,
                        height: 52,
                        child: _sending
                            ? const Center(
                                child: SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                                ),
                              )
                            : const Icon(Icons.send_rounded, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({super.key, required this.msg, required this.fromMe});

  final Map<String, dynamic> msg;
  final bool fromMe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final createdAt = DateTime.tryParse(msg['created_at'] as String? ?? '');
    const r = Radius.circular(20);
    const tail = Radius.circular(5);
    final text = (msg['content_encrypted'] as String?) ?? '';
    return Align(
      alignment: fromMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 9),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
        decoration: BoxDecoration(
          color: fromMe ? FriendColors.primary : FriendColors.surface,
          border: fromMe ? null : Border.all(color: FriendColors.border, width: 2),
          borderRadius: BorderRadius.only(topLeft: r, topRight: r, bottomLeft: fromMe ? r : tail, bottomRight: fromMe ? tail : r),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text.isNotEmpty ? text : trx('Attachment', 'አባሪ'),
              style: theme.bodyMedium?.copyWith(color: fromMe ? Colors.white : FriendColors.textPrimary),
            ),
            if (createdAt != null)
              Text(
                trDate('h:mm a', createdAt),
                style: theme.labelSmall?.copyWith(color: fromMe ? Colors.white.withValues(alpha: 0.8) : FriendColors.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}
