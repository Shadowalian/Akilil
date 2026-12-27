import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_user/l10n/tr.dart';

typedef _Item = Map<String, dynamic>;

/// Opening a circle joins it, and tells us its name.
final _channelProvider = FutureProvider.autoDispose.family<_Item, String>((ref, id) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/community/channels/$id');
  return res.data ?? const {};
});

/// The newest posts; [pages] grows with "Show older posts".
typedef _Feed = ({String channel, int pages});
final _postsProvider = FutureProvider.autoDispose.family<({List<_Item> posts, bool more}), _Feed>((ref, feed) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
    '/community/channels/${feed.channel}/posts',
    queryParameters: {'per_page': 20 * feed.pages},
  );
  final meta = (res.data?['meta'] as Map?) ?? const {};
  return (
    posts: ((res.data?['data'] as List?) ?? const []).cast<_Item>(),
    more: 20 * feed.pages < 100 && ((meta['last_page'] as num?) ?? 1) > 1,
  );
});

final _commentsProvider = FutureProvider.autoDispose.family<List<_Item>, int>((ref, postId) async {
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
    '/community/posts/$postId/comments',
    queryParameters: {'per_page': 100},
  );
  return ((res.data?['data'] as List?) ?? const []).cast<_Item>();
});

String get _tryAgainText => trx("That didn't work. Try again.", 'አልተሳካም። እንደገና ይሞክሩ።');

void _say(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Runs a change. Returns whether it worked; says so when it did not.
Future<bool> _change(BuildContext context, Future<void> Function() change) async {
  try {
    await change();
    return true;
  } on DioException catch (e) {
    if (context.mounted) _say(context, apiErrorMessage(e.response?.data, _tryAgainText));
    return false;
  }
}

/// One circle: its name, the posts, and a place to write.
class CommunityFeedScreen extends ConsumerStatefulWidget {
  const CommunityFeedScreen({super.key, required this.channelId});
  final String channelId;

  @override
  ConsumerState<CommunityFeedScreen> createState() => _CommunityFeedScreenState();
}

class _CommunityFeedScreenState extends ConsumerState<CommunityFeedScreen> {
  int _pages = 1;

  Future<bool> _post(String text) => _change(context, () async {
        await ref.read(dioProvider).post('/community/channels/${widget.channelId}/posts', data: {'content': text});
        ref.invalidate(_postsProvider);
      });

  @override
  Widget build(BuildContext context) {
    final feed = _postsProvider((channel: widget.channelId, pages: _pages));
    final channel = ref.watch(_channelProvider(widget.channelId)).valueOrNull;
    final about = (channel?['description'] as String?)?.trim() ?? '';

    return FriendTabScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(FriendLayout.horizontal - 12, 8, FriendLayout.horizontal, 0),
            child: Align(alignment: Alignment.centerLeft, child: FriendBackButton()),
          ),
          FriendPageHeader(
            eyebrow: tr('Circles'),
            title: channel?['name'] as String? ?? '…',
            subtitle: about.isNotEmpty ? about : tr('Say something — one tap away.'),
          ),
          Expanded(
            child: RefreshIndicator(
              color: FriendColors.primary,
              onRefresh: () async => ref.invalidate(feed),
              child: ref.watch(feed).when(
                    skipLoadingOnReload: true,
                    loading: () => const FriendLoader(),
                    error: (_, _) => ListView(
                      children: [
                        FriendEmptyState(
                          icon: Icons.cloud_off_outlined,
                          title: trx("Couldn't load posts", 'ጽሁፎችን መጫን አልተቻለም'),
                          message: tr('Check your connection and try again.'),
                          ctaLabel: tr('Retry'),
                          onCta: () => ref.invalidate(feed),
                        ),
                      ],
                    ),
                    data: (page) => page.posts.isEmpty
                        ? ListView(
                            children: [
                              FriendEmptyState(
                                icon: Icons.chat_bubble_outline,
                                title: tr('Quiet in here'),
                                message: tr('Be the first to say something.'),
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 0, FriendLayout.horizontal, 12),
                            itemCount: page.posts.length + (page.more ? 1 : 0),
                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                            itemBuilder: (context, i) => i == page.posts.length
                                ? TextButton(
                                    onPressed: () => setState(() => _pages++),
                                    child: Text(trx('Show older posts', 'የቆዩ ጽሁፎችን አሳይ')),
                                  )
                                : _PostCard(key: ValueKey(page.posts[i]['id']), post: page.posts[i]),
                          ),
                  ),
            ),
          ),
          _Composer(hint: tr('Share something…'), onSend: _post),
        ],
      ),
    );
  }
}

/// Who wrote it and when, with a menu to report it, or delete your own.
class _Byline extends ConsumerWidget {
  const _Byline({required this.item, required this.path, required this.onDeleted, this.small = false});
  final _Item item;

  /// `/community/posts/3` or `/community/comments/3`.
  final String path;
  final VoidCallback onDeleted;
  final bool small;

  static List<(String, String)> get _reasons => [
        ('harassment', trx('Bullying or hate', 'ትንኮሳ ወይም ጥላቻ')),
        ('self_harm_concern', trx('They may hurt themselves', 'ራሳቸውን ሊጎዱ ይችላሉ')),
        ('inappropriate', trx('Not appropriate', 'ተገቢ ያልሆነ')),
        ('misinformation', trx('False information', 'የተሳሳተ መረጃ')),
        ('spam', trx('Spam or advertising', 'ማስታወቂያ ወይም አይፈለጌ')),
        ('other', trx('Something else', 'ሌላ')),
      ];

  Future<void> _report(BuildContext context, WidgetRef ref) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text(trx('What is wrong with it?', 'ችግሩ ምንድን ነው?')),
        children: [
          for (final (value, label) in _reasons)
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () => Navigator.pop(d, value),
              child: Text(label),
            ),
        ],
      ),
    );
    if (reason == null || !context.mounted) return;
    final ok = await _change(context, () => ref.read(dioProvider).post('$path/report', data: {'reason': reason}));
    if (ok && context.mounted) _say(context, trx('Thank you. A moderator will look at it.', 'እናመሰግናለን። አወያይ ይመለከተዋል።'));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Delete this?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Delete'))),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    if (await _change(context, () => ref.read(dioProvider).delete(path))) onDeleted();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final author = (item['author'] as Map?)?['name'] as String? ?? trx('Someone', 'አንድ ሰው');
    final created = DateTime.tryParse(item['created_at'] as String? ?? '');
    final mine = item['is_mine'] == true;
    return Row(
      children: [
        FriendAvatar(size: small ? 30 : 40, initials: personInitial(author)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mine ? trx('$author (you)', '$author (እርስዎ)') : author,
                style: small ? theme.textTheme.titleSmall : theme.textTheme.titleMedium,
              ),
              if (created != null) Text(trDate('MMM d · h:mm a', created), style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        PopupMenuButton<bool>(
          tooltip: trx('More', 'ተጨማሪ'),
          icon: const Icon(Icons.more_vert_rounded, size: 20, color: FriendColors.textMuted),
          onSelected: (_) => mine ? _delete(context, ref) : _report(context, ref),
          itemBuilder: (_) => [
            PopupMenuItem(value: true, child: Text(mine ? tr('Delete') : trx('Report', 'ሪፖርት አድርግ'))),
          ],
        ),
      ],
    );
  }
}

class _PostCard extends ConsumerStatefulWidget {
  const _PostCard({super.key, required this.post, this.opensComments = true});
  final _Item post;
  final bool opensComments;

  @override
  ConsumerState<_PostCard> createState() => _PostCardState();
}

class _PostCardState extends ConsumerState<_PostCard> {
  late bool _liked = widget.post['liked'] == true;
  late int _likes = (widget.post['likes_count'] as num?)?.toInt() ?? 0;

  @override
  void didUpdateWidget(_PostCard old) {
    super.didUpdateWidget(old);
    if (old.post != widget.post) {
      _liked = widget.post['liked'] == true;
      _likes = (widget.post['likes_count'] as num?)?.toInt() ?? 0;
    }
  }

  /// The heart fills at once; it goes back if the server says no.
  Future<void> _toggleLike() async {
    void set(bool liked) => setState(() {
          _likes = (_likes + (liked ? 1 : -1)).clamp(0, 1 << 30);
          _liked = liked;
        });
    final liked = !_liked;
    set(liked);
    final ok = await _change(
      context,
      () => ref.read(dioProvider).post('/community/posts/${widget.post['id']}/like', data: {'liked': liked}),
    );
    if (!ok && mounted) set(!liked);
  }

  void _openComments() => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _CommentsSheet(post: {...widget.post, 'liked': _liked, 'likes_count': _likes}),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final post = widget.post;
    final comments = (post['comments_count'] as num?)?.toInt() ?? 0;
    return CandyCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Byline(
            item: post,
            path: '/community/posts/${post['id']}',
            onDeleted: () {
              ref.invalidate(_postsProvider);
              if (!widget.opensComments) Navigator.of(context).pop();
            },
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SelectableText(post['content'] as String? ?? '', style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
          ),
          Row(
            children: [
              TextButton.icon(
                onPressed: _toggleLike,
                icon: Icon(_liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    size: 20, color: _liked ? FriendColors.error : FriendColors.textMuted),
                label: Text(_likes == 0 ? trx('Like', 'ውደድ') : '$_likes'),
              ),
              if (widget.opensComments)
                TextButton.icon(
                  onPressed: _openComments,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20, color: FriendColors.textMuted),
                  label: Text(comments == 0 ? trx('Comment', 'አስተያየት') : trx('$comments comments', '$comments አስተያየቶች')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CommentsSheet extends ConsumerWidget {
  const _CommentsSheet({required this.post});
  final _Item post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = (post['id'] as num).toInt();
    final theme = Theme.of(context);
    void reload() {
      ref.invalidate(_commentsProvider(id));
      ref.invalidate(_postsProvider);
    }

    // Its own Scaffold: messages show here, and the box stays above the keyboard.
    return FractionallySizedBox(
      heightFactor: 0.92,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 4, FriendLayout.horizontal, 12),
                children: [
                  _PostCard(post: post, opensComments: false),
                  const SizedBox(height: 16),
                  ...ref.watch(_commentsProvider(id)).when(
                        skipLoadingOnReload: true,
                        loading: () => const [Padding(padding: EdgeInsets.all(24), child: FriendLoader())],
                        error: (_, _) => [
                          TextButton(
                            onPressed: () => ref.invalidate(_commentsProvider(id)),
                            child: Text(trx("Couldn't load comments. Try again.", 'አስተያየቶችን መጫን አልተቻለም። እንደገና ይሞክሩ።')),
                          ),
                        ],
                        data: (comments) => [
                          if (comments.isEmpty)
                            Text(trx('No comments yet.', 'እስካሁን አስተያየት የለም።'), textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                          for (final c in comments)
                            Padding(
                              key: ValueKey(c['id']),
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _Byline(item: c, path: '/community/comments/${c['id']}', small: true, onDeleted: reload),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 42, right: 12),
                                    child: Text(c['content'] as String? ?? '', style: theme.textTheme.bodyMedium),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                ],
              ),
            ),
            _Composer(
              hint: trx('Write something kind…', 'ደግ ነገር ይጻፉ…'),
              onSend: (text) => _change(context, () async {
                await ref.read(dioProvider).post('/community/posts/$id/comments', data: {'content': text});
                reload();
              }),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text box with a send button. Keeps the words when sending fails.
class _Composer extends StatefulWidget {
  const _Composer({required this.hint, required this.onSend});
  final String hint;
  final Future<bool> Function(String text) onSend;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _text = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final ok = await widget.onSend(text);
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder line(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(FriendRadii.pill),
          borderSide: BorderSide(color: color, width: width),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 8, FriendLayout.horizontal, 12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: widget.hint,
                  filled: true,
                  fillColor: FriendColors.surface,
                  border: line(FriendColors.border),
                  enabledBorder: line(FriendColors.border),
                  focusedBorder: line(FriendColors.primary, 1.5),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: trx('Send', 'ላክ'),
              onPressed: _sending ? null : _send,
              style: IconButton.styleFrom(backgroundColor: FriendColors.primary, foregroundColor: FriendColors.onPrimary),
              icon: const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
