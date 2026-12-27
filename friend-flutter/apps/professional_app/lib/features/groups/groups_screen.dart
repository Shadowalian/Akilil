import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../studio/studio_screens.dart';

final _proGroupsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/therapy-groups');
  return ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
});

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  Future<void> _createGroup(BuildContext context, WidgetRef ref) async {
    final id = await showDialog<Object>(context: context, builder: (_) => const _NewGroupDialog());
    ref.invalidate(_proGroupsProvider);
    if (id == null || !context.mounted) return;
    await context.push('/groups/$id');
    ref.invalidate(_proGroupsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_proGroupsProvider);
    return Scaffold(
      appBar: AppBar(titleSpacing: FriendLayout.horizontal, title: Text(tr('Groups'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createGroup(context, ref),
        icon: const Icon(Icons.add_rounded, size: 26),
        label: Text(tr('New group')),
      ),
      body: async.when(
        loading: () => const FriendLoader(),
        error: (_, _) => FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: tr("Couldn't load groups."),
          ctaLabel: tr('Try again'),
          onCta: () => ref.invalidate(_proGroupsProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 80),
              child: FriendEmptyState(
                icon: Icons.groups_2_outlined,
                title: trx('Bring people together', 'ሰዎችን ያሰባስቡ'),
                message: trx('Create a group and invite your clients. Only the people you invite can see it.', 'ቡድን ፈጥረው ደንበኞችዎን ይጋብዙ። የሚያዩት የጋበዟቸው ብቻ ናቸው።'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(_proGroupsProvider),
            child: FriendContentWidth(
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 8, FriendLayout.horizontal, 110),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final g = list[i];
                  final theme = Theme.of(context).textTheme;
                  final members = (g['member_count'] as num?)?.toInt() ?? 0;
                  final open = g['is_open'] == true;
                  return FriendPopIn(
                    index: i,
                    child: FriendChunky(
                      onTap: () async {
                        await context.push('/groups/${g['id']}');
                        ref.invalidate(_proGroupsProvider);
                      },
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          FriendIconTile(
                            icon: g['is_cooking_class'] == true ? Icons.restaurant_rounded : Icons.groups_2_rounded,
                            color: FriendColors.vivid[(i + 2) % FriendColors.vivid.length],
                            size: 54,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g['title'] as String? ?? tr('Group'), style: theme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                                Text(members == 1 ? trx('1 member', '1 አባል') : trx('$members members', '$members አባላት'), style: theme.bodySmall),
                                const SizedBox(height: 6),
                                FriendStatusChip(
                                  label: open ? trx('Anyone can join', 'ማንም መቀላቀል ይችላል') : trx('Private', 'የግል'),
                                  color: open ? FriendColors.success : FriendColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 28, color: FriendColors.borderStrong),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Name the group and choose who can see it. Says what is wrong instead of
/// closing without a word. Returns the new group's id.
class _NewGroupDialog extends ConsumerStatefulWidget {
  const _NewGroupDialog();

  @override
  ConsumerState<_NewGroupDialog> createState() => _NewGroupDialogState();
}

class _NewGroupDialogState extends ConsumerState<_NewGroupDialog> {
  final _title = TextEditingController();
  bool? _open;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _create(bool open) async {
    final title = _title.text.trim();
    if (title.length < 2) {
      setState(() => _error = trx('Give the group a name first.', 'መጀመሪያ ለቡድኑ ስም ይስጡ።'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final fallback = trx("Couldn't create the group. Check your connection and try again.", 'ቡድኑን መፍጠር አልተቻለም። ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።');
    try {
      final res = await ref.read(dioProvider).post<Map<String, dynamic>>('/therapy-groups', data: {'title': title, 'is_open': open});
      if (mounted) Navigator.pop(context, (res.data?['group'] as Map?)?['id']);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _why(e, fallback);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // A cooking class is something people sign up for; therapy is private.
    final open = _open ?? (ref.watch(myProfileProvider).valueOrNull?['is_chef'] == true);
    return AlertDialog(
      title: Text(trx('New group', 'አዲስ ቡድን')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              maxLength: 160,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: tr('Group title'), errorText: _error, errorMaxLines: 4, counterText: ''),
            ),
            const SizedBox(height: 8),
            _OpenSwitch(value: open, onChanged: _busy ? null : (v) => setState(() => _open = v)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(tr('Cancel'))),
        FilledButton(onPressed: _busy ? null : () => _create(open), child: Text(_busy ? trx('Creating…', 'በመፍጠር ላይ…') : tr('Create'))),
      ],
    );
  }
}

String _why(Object e, String fallback) =>
    e is DioException && e.response != null ? apiErrorMessage(e.response?.data, fallback) : fallback;

class _OpenSwitch extends StatelessWidget {
  const _OpenSwitch({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(trx('Anyone can join', 'ማንም መቀላቀል ይችላል')),
    subtitle: Text(
      value
          ? trx('Every client on Akilil can see this group and join it.', 'በአኪልል ላይ ያለ ደንበኛ ሁሉ ይህን ቡድን አይቶ መቀላቀል ይችላል።')
          : trx('Private. Only the people you invite can see it.', 'የግል። የሚያዩት የጋበዟቸው ብቻ ናቸው።'),
    ),
    value: value,
    onChanged: onChanged,
  );
}

class GroupDetailScreen extends ConsumerStatefulWidget {
  const GroupDetailScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen> {
  Map<String, dynamic>? _group;
  List<Map<String, dynamic>> _meetings = const [];
  List<Map<String, dynamic>> _members = const [];
  List<Map<String, dynamic>> _canInvite = const [];
  bool _busy = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      // Only the first time: after that the page stays up while it refreshes.
      _loading = _group == null;
      _error = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final base = '/therapy-groups/${widget.groupId}';
      final [g, m, p] = await Future.wait([
        dio.get<Map<String, dynamic>>(base),
        dio.get<Map<String, dynamic>>('$base/meetings'),
        dio.get<Map<String, dynamic>>('$base/members'),
      ]);
      if (!mounted) return;
      _setPeople(p.data);
      setState(() {
        _group = (g.data?['group'] as Map<String, dynamic>?) ?? g.data;
        _meetings = ((m.data?['data'] as List?) ?? const [])
            .cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_group == null) _error = tr("Couldn't load group.");
      });
    }
  }

  void _setPeople(Map<String, dynamic>? data) => setState(() {
    _members = ((data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
    _canInvite = ((data?['can_invite'] as List?) ?? const []).cast<Map<String, dynamic>>();
  });

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  /// Runs one action at a time and says why when it fails.
  Future<bool> _do(Future<void> Function(Dio dio) action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action(ref.read(dioProvider));
      return true;
    } catch (e) {
      if (mounted) _say(_why(e, trx("That didn't go through. Check your connection and try again.", 'አልተሳካም። ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።')));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _sure(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(trx('Go back', 'ተመለስ'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  Future<int?> _newMeeting(DateTime when, {int? recipeId}) async {
    int? id;
    await _do((dio) async {
      final res = await dio.post<Map<String, dynamic>>(
        '/therapy-groups/${widget.groupId}/meetings',
        data: {
          'scheduled_at': when.toUtc().toIso8601String(),
          'title': _group?['title'],
          'duration_minutes': 60,
          if (recipeId != null) 'recipe_id': recipeId,
        },
      );
      id = ((res.data?['meeting'] as Map?)?['id'] as num?)?.toInt();
    });
    return id;
  }

  Future<void> _startNow() async {
    final id = await _newMeeting(DateTime.now().add(const Duration(minutes: 1)));
    if (id != null && mounted) await _startMeeting(id);
  }

  Future<void> _planMeeting() async {
    // A cooking class needs a recipe and a day's notice so people can shop.
    final isCooking = _group?['is_cooking_class'] == true;
    int? recipeId;
    if (isCooking) {
      recipeId = await pickPublishedRecipe(context, ref);
      if (recipeId == null || !mounted) return;
    }
    final when = await pickDateTime(context, earliest: DateTime.now().add(isCooking ? const Duration(hours: 25) : const Duration(minutes: 30)));
    if (when == null || !mounted) return;
    if (await _newMeeting(when, recipeId: recipeId) != null) await _load();
  }

  Future<void> _startMeeting(int meetingId) async {
    await context.push('/groups/meetings/$meetingId/host');
    if (mounted) await _load();
  }

  Future<void> _endMeeting(int id) async {
    if (!await _sure(
      trx('End this call?', 'ጥሪው ይጠናቀቅ?'),
      trx('It closes for everyone and your earnings are recorded.', 'ለሁሉም ይዘጋል፤ ገቢዎም ይመዘገባል።'),
      trx('End call', 'ጥሪውን ጨርስ'),
    )) {
      return;
    }
    if (await _do((dio) => dio.post('/therapy-group-meetings/$id/end'))) await _load();
  }

  Future<void> _cancelMeeting(int id) async {
    if (!await _sure(
      trx('Cancel this meeting?', 'ስብሰባው ይሰረዝ?'),
      trx('Anyone who paid for a seat gets their money back.', 'ለቦታ የከፈሉ ሁሉ ገንዘባቸው ይመለሳል።'),
      trx('Cancel meeting', 'ስብሰባውን ሰርዝ'),
    )) {
      return;
    }
    if (await _do((dio) => dio.post('/therapy-group-meetings/$id/cancel'))) await _load();
  }

  Future<void> _setOpen(bool open) async {
    if (await _do((dio) => dio.put('/therapy-groups/${widget.groupId}', data: {'is_open': open}))) await _load();
  }

  Future<void> _invite() async {
    if (_canInvite.isEmpty) {
      _say(
        _members.isEmpty
            ? trx('You can invite clients once they have booked with you.', 'ደንበኞች ከእርስዎ ጋር ቀጠሮ ከያዙ በኋላ መጋበዝ ይችላሉ።')
            : trx('All your clients are already here.', 'ሁሉም ደንበኞችዎ እዚህ አሉ።'),
      );
      return;
    }
    final who = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useRootNavigator: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(trx('Invite one of your clients', 'ከደንበኞችዎ አንዱን ይጋብዙ'), style: Theme.of(sheet).textTheme.titleMedium)),
            for (final c in _canInvite)
              ListTile(
                leading: const Icon(Icons.person_add_alt_rounded),
                title: Text('${c['name'] ?? tr('Client')}'),
                onTap: () => Navigator.pop(sheet, c),
              ),
          ],
        ),
      ),
    );
    if (who == null) return;
    final ok = await _do((dio) async {
      final res = await dio.post<Map<String, dynamic>>('/therapy-groups/${widget.groupId}/members', data: {'user_id': who['user_id']});
      if (mounted) _setPeople(res.data);
    });
    if (ok && mounted) _say(trx('Invited ${who['name']}. They decide whether to join.', '${who['name']} ተጋብዘዋል። መቀላቀሉን እነሱ ይወስናሉ።'));
  }

  Future<void> _remove(Map<String, dynamic> m) async {
    if (!await _sure(
      trx('Remove ${m['name']}?', '${m['name']} ይወገዱ?'),
      trx('They can no longer see this group or its calls.', 'ከእንግዲህ ይህን ቡድንም ሆነ ጥሪዎቹን ማየት አይችሉም።'),
      trx('Remove', 'አስወግድ'),
    )) {
      return;
    }
    await _do((dio) async {
      final res = await dio.delete<Map<String, dynamic>>('/therapy-groups/${widget.groupId}/members/${m['user_id']}');
      if (mounted) _setPeople(res.data);
    });
  }

  Future<void> _archive() async {
    if (!await _sure(
      trx('Archive this group?', 'ቡድኑ ወደ ማህደር ይግባ?'),
      trx('Members will no longer be able to meet here.', 'አባላት ከእንግዲህ እዚህ መገናኘት አይችሉም።'),
      trx('Archive', 'ወደ ማህደር'),
    )) {
      return;
    }
    if (!await _do((dio) => dio.post('/therapy-groups/${widget.groupId}/archive'))) return;
    ref.invalidate(_proGroupsProvider);
    if (mounted) context.canPop() ? context.pop() : context.go('/groups');
  }

  Widget _meetingCard(Map<String, dynamic> m) {
    final theme = Theme.of(context).textTheme;
    final status = m['status'];
    final live = status == 'live';
    final canStart = status == 'scheduled' || live;
    final (label, color) = switch (status) {
      'live' => (trx('Live now', 'አሁን በቀጥታ'), FriendColors.live),
      'scheduled' => (tr('Upcoming'), FriendColors.success),
      'cancelled' => (tr('Cancelled'), FriendColors.error),
      _ => (tr('Ended'), FriendColors.textSecondary),
    };
    return CandyCard(
      tint: live ? FriendColors.live : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(m['title'] as String? ?? tr('Meeting'), style: theme.titleMedium)),
              const SizedBox(width: 8),
              FriendStatusChip(label: label, color: color),
            ],
          ),
          const SizedBox(height: 2),
          Text(trDate('EEE d MMM, h:mm a', DateTime.parse(m['scheduled_at'] as String)), style: theme.bodySmall),
          if (canStart) ...[
            const SizedBox(height: 12),
            FriendGlowButton(
              label: live ? trx('Rejoin', 'ተመልሰው ይግቡ') : tr('Start'),
              icon: Icons.videocam_rounded,
              onPressed: () => _startMeeting((m['id'] as num).toInt()),
            ),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: FriendColors.error),
              onPressed: () => live ? _endMeeting((m['id'] as num).toInt()) : _cancelMeeting((m['id'] as num).toInt()),
              child: Text(live ? trx('End call', 'ጥሪውን ጨርስ') : trx('Cancel meeting', 'ስብሰባውን ሰርዝ')),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: FriendLoader(),
      );
    }
    if (_error != null || _group == null) {
      return Scaffold(
        appBar: AppBar(),
        body: FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: _error ?? tr('Missing group'),
          ctaLabel: tr('Try again'),
          onCta: _load,
        ),
      );
    }
    final title = _group!['title'] as String? ?? tr('Group');
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: trx('Archive', 'ወደ ማህደር'),
            icon: const Icon(Icons.archive_outlined),
            onPressed: _archive,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if ('${_group!['description'] ?? ''}'.trim().isNotEmpty) ...[
            BuddySays(text: '${_group!['description']}'.trim()),
            const SizedBox(height: 18),
          ],
          if (_group?['is_cooking_class'] != true && !_meetings.any((m) => m['status'] == 'live')) ...[
            FriendGlowButton(
              label: trx('Start now', 'አሁን ጀምር'),
              icon: Icons.videocam_rounded,
              expanded: true,
              busy: _busy,
              onPressed: _startNow,
            ),
            const SizedBox(height: 10),
          ],
          FriendGlowButton(
            label: _group?['is_cooking_class'] == true ? trx('Schedule a class', 'ክፍል ያቅዱ') : trx('Plan a time', 'ሰዓት ያቅዱ'),
            icon: Icons.event_rounded,
            expanded: true,
            secondary: _group?['is_cooking_class'] != true,
            onPressed: _planMeeting,
          ),
          const SizedBox(height: 28),
          FriendSectionLabel(tr('Meetings')),
          if (_meetings.isEmpty)
            CandyCard(child: Text(tr('No meetings yet.'), style: Theme.of(context).textTheme.bodyMedium))
          else
            for (final (i, m) in _meetings.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FriendPopIn(index: i, child: _meetingCard(m)),
              ),
          const SizedBox(height: 16),
          FriendSectionLabel(trx('People', 'ሰዎች')),
          CandyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _OpenSwitch(value: _group?['is_open'] == true, onChanged: _busy ? null : _setOpen),
                for (final m in _members)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_rounded),
                    title: Text('${m['name'] ?? tr('Client')}'),
                    subtitle: m['status'] == 'invited' ? Text(trx('Invited, no answer yet', 'ተጋብዘዋል፣ ገና አልመለሱም')) : null,
                    trailing: IconButton(
                      tooltip: trx('Remove', 'አስወግድ'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _remove(m),
                    ),
                  ),
                const SizedBox(height: 8),
                FriendGlowButton(
                  label: trx('Invite a client', 'ደንበኛ ይጋብዙ'),
                  icon: Icons.person_add_alt_rounded,
                  secondary: true,
                  onPressed: _invite,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Host / join a group meeting room (same Jitsi embed as 1:1).
class GroupMeetingHostScreen extends ConsumerStatefulWidget {
  const GroupMeetingHostScreen({
    super.key,
    required this.meetingId,
    this.asHost = true,
  });

  final String meetingId;
  final bool asHost;

  @override
  ConsumerState<GroupMeetingHostScreen> createState() =>
      _GroupMeetingHostScreenState();
}

class _GroupMeetingHostScreenState
    extends ConsumerState<GroupMeetingHostScreen> {
  String? _roomUrl;
  String? _jwt;
  String? _displayName;
  bool _starting = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final path = widget.asHost
          ? '/therapy-group-meetings/${widget.meetingId}/start'
          : '/therapy-group-meetings/${widget.meetingId}/join';
      final res = await dio.post<Map<String, dynamic>>(path);
      final session =
          (res.data?['session'] as Map<String, dynamic>?) ?? const {};
      if (!mounted) return;
      setState(() {
        _roomUrl = session['room_url'] as String?;
        _jwt = session['token'] as String?;
        _displayName = res.data?['display_name'] as String? ?? tr('Akilil');
        _starting = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = e.response?.data is Map
            ? (e.response!.data['message'] ?? tr("Couldn't open room")).toString()
            : tr("Couldn't open room");
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = tr("Couldn't open room");
      });
    }
  }

  /// Closes the meeting on the server, trying again over a bad connection: a
  /// call nobody closed would stay "live" for everyone.
  Future<void> _end() async {
    final failed = trx('The call did not close. Tap "End call" on the group page.', 'ጥሪው አልተዘጋም። በቡድኑ ገጽ ላይ "ጥሪውን ጨርስ" የሚለውን ይንኩ።');
    final messenger = ScaffoldMessenger.of(context);
    final dio = ref.read(dioProvider);
    for (var i = 0; ; i++) {
      try {
        await dio.post('/therapy-group-meetings/${widget.meetingId}/end');
        break;
      } catch (_) {
        if (i == 2) {
          messenger.showSnackBar(SnackBar(content: Text(failed)));
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    _close();
  }

  void _close() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/groups');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: FriendEmptyState(
          icon: Icons.videocam_off_outlined,
          title: tr("Couldn't open video"),
          message: _error,
          ctaLabel: tr('Retry'),
          onCta: _open,
        ),
      );
    }
    if (_starting || _roomUrl == null) {
      return const Scaffold(
        body: FriendLoader(),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: JitsiSessionView(
        roomUrl: _roomUrl!,
        jwt: _jwt,
        displayName: _displayName,
        mode: JitsiRoomMode.group,
        title: tr('Group session'),
        isHost: widget.asHost,
        // Ends the meeting for everyone and books the earnings.
        onEnd: widget.asHost ? _end : null,
        onLeave: _close,
      ),
    );
  }
}
