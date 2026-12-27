import 'package:friend_user/l10n/tr.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../profile/my_details.dart';

final _clientGroupsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>(
    '/therapy-groups',
    queryParameters: {'discover': true},
  );
  return ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
});

/// Joins a group (open, or one they were invited to). Someone whose age we do
/// not know yet is taken to where they can add it. True once they are in.
Future<bool> _joinGroup(BuildContext context, WidgetRef ref, Object? id) async {
  final fallback = trx("Couldn't join. Check your connection and try again.", 'መቀላቀል አልተቻለም። ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።');
  try {
    await withBirthDate(context, () => ref.read(dioProvider).post('/therapy-groups/$id/join'), why: birthDateForGroups);
    ref.invalidate(_clientGroupsProvider);
    return true;
  } catch (e) {
    if (!context.mounted) return false;
    final data = e is DioException ? e.response?.data : null;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(data == null ? fallback : apiErrorMessage(data, fallback)),
    ));
    return false;
  }
}

class ClientGroupsScreen extends ConsumerWidget {
  const ClientGroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_clientGroupsProvider);
    return FriendTabScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(FriendLayout.horizontal - 12, 8, FriendLayout.horizontal, 8),
            child: Align(alignment: Alignment.centerLeft, child: FriendBackButton()),
          ),
          FriendPageHeader(
            eyebrow: tr('Together'),
            title: tr('Group therapy'),
            subtitle: trx('Groups you are invited to, and ones open to everyone.', 'የተጋበዙባቸው እና ለሁሉም ክፍት የሆኑ ቡድኖች።'),
          ),
          Expanded(
            child: async.when(
              loading: () =>
                  const FriendLoader(),
              error: (_, __) => FriendEmptyState(
                icon: Icons.cloud_off_outlined,
                title: tr("Couldn't load groups"),
                ctaLabel: tr('Try again'),
                onCta: () => ref.invalidate(_clientGroupsProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return FriendEmptyState(
                    icon: Icons.groups_outlined,
                    title: trx('No groups yet', 'እስካሁን ቡድን የለም'),
                    message: trx('When your professional invites you to a group, it shows here.', 'ባለሙያዎ ወደ ቡድን ሲጋብዙዎት እዚህ ይታያል።'),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(_clientGroupsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(FriendLayout.horizontal),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final g = list[i];
                      final isMember = g['is_member'] == true;
                      final invited = !isMember && g['is_invited'] == true;
                      return CandyCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (invited) ...[
                              FriendStatusChip(label: trx('You are invited', 'ተጋብዘዋል'), color: FriendColors.success),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              g['title'] as String? ?? tr('Group'),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if ((g['description'] as String?)?.isNotEmpty ==
                                true) ...[
                              const SizedBox(height: 6),
                              Text(
                                g['description'] as String,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: FriendColors.textSecondary),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Text(
                                  trx('${g['member_count'] ?? 0} members', '${g['member_count'] ?? 0} አባላት'),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const Spacer(),
                                if (isMember)
                                  FilledButton(
                                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                                    child: Text(tr('Open')),
                                    onPressed: () =>
                                        context.push('/groups/${g['id']}'),
                                  )
                                else ...[
                                  if (invited)
                                    TextButton(
                                      onPressed: () async {
                                        try {
                                          await ref.read(dioProvider).post('/therapy-groups/${g['id']}/leave');
                                        } on DioException catch (e) {
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiErrorMessage(e.response?.data))));
                                        }
                                        ref.invalidate(_clientGroupsProvider);
                                      },
                                      child: Text(trx('Decline', 'አልቀበልም')),
                                    ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                                    child: Text(invited ? tr('Join') : tr('Join group')),
                                    onPressed: () async {
                                      if (await _joinGroup(context, ref, g['id']) && context.mounted) {
                                        context.push('/groups/${g['id']}');
                                      }
                                    },
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ClientGroupDetailScreen extends ConsumerStatefulWidget {
  const ClientGroupDetailScreen({super.key, required this.groupId});
  final String groupId;

  @override
  ConsumerState<ClientGroupDetailScreen> createState() =>
      _ClientGroupDetailScreenState();
}

class _ClientGroupDetailScreenState
    extends ConsumerState<ClientGroupDetailScreen> {
  Map<String, dynamic>? _group;
  List<Map<String, dynamic>> _meetings = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = _group == null);
    try {
      final dio = ref.read(dioProvider);
      final g =
          await dio.get<Map<String, dynamic>>('/therapy-groups/${widget.groupId}');
      final m = await dio.get<Map<String, dynamic>>(
        '/therapy-groups/${widget.groupId}/meetings',
      );
      if (!mounted) return;
      setState(() {
        _group = (g.data?['group'] as Map<String, dynamic>?) ?? g.data;
        _meetings = ((m.data?['data'] as List?) ?? const [])
            .cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _post(String path, String ok) async {
    try {
      await withBirthDate(context, () => ref.read(dioProvider).post(path), why: birthDateForMoney);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok)));
      _load();
    } on DioException catch (e) {
      if (!mounted) return;
      if (e.response?.statusCode == 402) {
        final info = e.response?.data;
        final required = info is Map ? info['required_cents'] as num? : null;
        final balance = info is Map ? info['balance_cents'] as num? : null;
        final paid = await context.push<bool>(
            required == null ? '/wallet' : '/wallet?need=${(required - (balance ?? 0)).toInt()}');
        // They already asked for the seat: once paid, finish it for them.
        if (paid == true && mounted) await _post(path, ok);
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(apiErrorMessage(e.response?.data))));
    }
  }

  /// Reserve → (cooking: confirm ingredients) → join when the host is live.
  Widget _meetingAction(Map<String, dynamic> m) {
    final seat = m['my_seat'] as Map?;
    final hasSeat = seat?['status'] == 'reserved';
    final price = (m['price_cents'] as num?)?.toInt() ?? 0;
    final recipe = m['recipe'] as Map?;
    final status = m['status'] as String? ?? '';
    if (status != 'scheduled' && status != 'live') {
      return Text(status == 'cancelled' ? tr('Cancelled') : trx('Ended', 'አብቅቷል'), style: Theme.of(context).textTheme.bodySmall);
    }
    if (!hasSeat && price > 0) {
      return FilledButton(
        onPressed: () => _post('/therapy-group-meetings/${m['id']}/reserve', trx('Seat reserved', 'ቦታ ተይዟል')),
        child: Text(trx('Reserve · ${formatMoney(price, m['currency'] as String?)}', 'ቦታ ይያዙ · ${formatMoney(price, m['currency'] as String?)}')),
      );
    }
    if (recipe != null && seat?['ingredients_confirmed'] != true) {
      return FilledButton.tonal(
        onPressed: () async {
          if (!hasSeat) await _post('/therapy-group-meetings/${m['id']}/reserve', trx('Seat reserved', 'ቦታ ተይዟል'));
          if (!mounted) return;
          await context.push('/recipes/${recipe['id']}?meeting=${m['id']}');
          _load();
        },
        child: Text(tr('Ingredients')),
      );
    }
    if (status == 'live') {
      return FilledButton(
        onPressed: () async {
          await context.push('/groups/meetings/${m['id']}/join');
          if (mounted) _load();
        },
        child: Text(tr('Join')),
      );
    }
    return Text(hasSeat ? trx('Seat reserved', 'ቦታ ተይዟል') : tr('Scheduled'), style: Theme.of(context).textTheme.bodySmall);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: FriendLoader(),
      );
    }
    if (_group == null) {
      return Scaffold(
        appBar: AppBar(),
        body: FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: trx("Couldn't open this group", 'ይህን ቡድን መክፈት አልተቻለም'),
          ctaLabel: tr('Try again'),
          onCta: _load,
        ),
      );
    }
    final title = _group?['title'] as String? ?? tr('Group');
    final outside = _group?['is_member'] != true;
    return Scaffold(
      backgroundColor: FriendColors.background,
      appBar: AppBar(title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            tr('When your host starts a meeting, Join opens the shared video room.'),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: FriendColors.textSecondary,
                ),
          ),
          const SizedBox(height: 16),
          if (outside) ...[
            FriendGlowButton(
              label: tr('Join group'),
              icon: Icons.groups_rounded,
              expanded: true,
              onPressed: () async {
                if (await _joinGroup(context, ref, widget.groupId) && mounted) _load();
              },
            ),
            const SizedBox(height: 16),
          ],
          if (_meetings.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                trx('No meetings planned yet. You will see them here.', 'እስካሁን የታቀደ ስብሰባ የለም። ሲኖር እዚህ ያያሉ።'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          for (final m in _meetings)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CandyCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m['title'] as String? ?? 'Meeting', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      trDate('EEE MMM d · h:mm a', 
                        DateTime.parse(m['scheduled_at'] as String).toLocal(),
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
                    ),
                    if (m['recipe'] is Map) ...[
                      const SizedBox(height: 4),
                      Text(
                        trx('Cooking: ${(m['recipe'] as Map)['title']}', 'የሚበስለው፦ ${(m['recipe'] as Map)['title']}'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FriendColors.woodDeep),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (!outside) Align(alignment: Alignment.centerRight, child: _meetingAction(m)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ClientGroupMeetingScreen extends ConsumerStatefulWidget {
  const ClientGroupMeetingScreen({super.key, required this.meetingId});
  final String meetingId;

  @override
  ConsumerState<ClientGroupMeetingScreen> createState() =>
      _ClientGroupMeetingScreenState();
}

class _ClientGroupMeetingScreenState
    extends ConsumerState<ClientGroupMeetingScreen> {
  String? _roomUrl;
  String? _jwt;
  String? _displayName;
  bool _starting = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // After the first frame: it may have to open a sheet.
    WidgetsBinding.instance.addPostFrameCallback((_) => _join());
  }

  Future<void> _join() async {
    if (!mounted) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final dio = ref.read(dioProvider);
      final res = await withBirthDate(
        context,
        () => dio.post<Map<String, dynamic>>('/therapy-group-meetings/${widget.meetingId}/join'),
        why: birthDateForGroups,
      );
      if (!mounted) return;
      final session =
          (res.data?['session'] as Map<String, dynamic>?) ?? const {};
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
            ? (e.response!.data['message'] ?? trx("Couldn't join", 'መቀላቀል አልተቻለም')).toString()
            : trx("Couldn't join", 'መቀላቀል አልተቻለም');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _error = trx("Couldn't join", 'መቀላቀል አልተቻለም');
      });
    }
  }

  Future<bool> _isOver() async {
    final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/therapy-group-meetings/${widget.meetingId}');
    return const {'ended', 'cancelled'}.contains((res.data?['meeting'] as Map?)?['status']);
  }

  void _close() {
    if (!mounted) return;
    context.canPop() ? context.pop() : context.go('/groups');
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(),
        body: FriendEmptyState(
          icon: Icons.videocam_off_outlined,
          title: trx("Couldn't join", 'መቀላቀል አልተቻለም'),
          message: _error,
          ctaLabel: tr('Retry'),
          onCta: _join,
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
        onLeave: _close,
        isOver: _isOver,
        onEnded: () {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(trx('The host ended this call. Thank you for coming.', 'አስተናጋጁ ጥሪውን ጨርሰዋል። ስለመጡ እናመሰግናለን።'))),
          );
          _close();
        },
      ),
    );
  }
}
