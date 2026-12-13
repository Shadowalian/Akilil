import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/features/clients/client_detail_screen.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

final _sessionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/professional/appointments');
  return ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
});

class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});

  Future<void> _respond(
    BuildContext context,
    WidgetRef ref,
    int id,
    bool accept,
  ) async {
    try {
      final dio = ref.read(dioProvider);
      await dio.post('/appointments/$id/${accept ? 'accept' : 'decline'}');
      ref.invalidate(_sessionsProvider);
      if (!context.mounted) return;
      if (accept) {
        context.push('/sessions/$id/host');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Request declined.'))),
        );
      }
    } on DioException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.response?.data is Map
                ? (e.response!.data['message'] ?? tr('Failed')).toString()
                : tr('Failed'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_sessionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Sessions')),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(_sessionsProvider),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
        error: (e, _) => FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: tr("Couldn't load sessions."),
          ctaLabel: tr('Try again'),
          onCta: () => ref.invalidate(_sessionsProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return FriendEmptyState(
              icon: Icons.event_available_outlined,
              title: tr('No sessions yet'),
              message: tr('No sessions yet. When a client books you, it shows up here.'),
            );
          }
          final now = DateTime.now();
          bool isListening(Map a) => a['kind'] == 'listening_request' && a['status'] == 'pending';
          final listening = list.where(isListening).toList();
          DateTime whenOf(Map a) => DateTime.tryParse(a['scheduled_at'] as String? ?? '') ?? now;
          // Upcoming = the room is open or will open. Everything whose room
          // has locked (or that was cancelled/completed) is Past.
          bool isUpcoming(Map a) {
            final state = a['join_state'] as String?;
            if (state != null) return state == 'open' || state == 'early';
            final status = a['status'] as String? ?? '';
            if (status == 'cancelled' || status == 'completed') return false;
            final minutes = (a['duration_minutes'] as num?)?.toInt() ?? 50;
            return whenOf(a).add(Duration(minutes: minutes + 15)).isAfter(now);
          }
          final upcoming = list.where((a) => !isListening(a) && isUpcoming(a)).toList()
            ..sort((a, b) => whenOf(a).compareTo(whenOf(b))); // soonest first
          final past = list.where((a) => !isListening(a) && !isUpcoming(a)).toList()
            ..sort((a, b) => whenOf(b).compareTo(whenOf(a))); // latest first
          final theme = Theme.of(context);

          return RefreshIndicator(
            color: FriendColors.primary,
            backgroundColor: FriendColors.surface,
            onRefresh: () async => ref.invalidate(_sessionsProvider),
            child: FriendContentWidth(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 8, FriendLayout.horizontal, 32),
                children: [
                  if (listening.isNotEmpty) ...[
                    FriendSectionLabel(tr('Listening requests')),
                    for (final a in listening)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CandyCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(((a['client'] as Map?)?['name'] as String?) ?? tr('Client'), style: theme.textTheme.titleSmall),
                              if ((a['client_note'] as String?)?.isNotEmpty == true) ...[
                                const SizedBox(height: 4),
                                Text(a['client_note'] as String, style: theme.textTheme.bodySmall),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: FriendGlowButton(
                                      label: tr('Decline'),
                                      secondary: true,
                                      expanded: true,
                                      onPressed: () => _respond(context, ref, (a['id'] as num).toInt(), false),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FriendGlowButton(
                                      label: tr('Accept & join'),
                                      expanded: true,
                                      onPressed: () => _respond(context, ref, (a['id'] as num).toInt(), true),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                  ],
                  FriendSectionLabel(tr('Upcoming')),
                  if (upcoming.isEmpty)
                    CandyCard(child: Text(tr('Nothing scheduled.'), style: theme.textTheme.bodySmall))
                  else
                    FriendListGroup(dividerIndent: 16, children: [for (final a in upcoming) _ApptTile(appt: a)]),
                  if (past.isNotEmpty) ...[
                    const SizedBox(height: FriendLayout.sectionGap),
                    FriendSectionLabel(tr('Past')),
                    FriendListGroup(dividerIndent: 16, children: [for (final a in past.take(20)) _ApptTile(appt: a, joinable: false)]),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ApptTile extends StatelessWidget {
  const _ApptTile({required this.appt, this.joinable = true});
  final Map<String, dynamic> appt;
  final bool joinable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startsAt = DateTime.parse(appt['scheduled_at'] as String);
    final guest = (appt['client'] as Map<String, dynamic>?) ?? const {};
    final name = guest['name'] as String? ?? tr('Guest');
    final status = appt['status'] as String? ?? 'pending';
    final kind = appt['kind'] as String? ?? 'scheduled';
    final waiting = kind == 'listening_request' && status == 'pending';
    // The server decides: the room opens 15 minutes before and locks
    // 15 minutes after the scheduled end.
    final duration = (appt['duration_minutes'] as num?)?.toInt() ?? 50;
    final joinState = appt['join_state'] as String? ??
        (DateTime.now().isAfter(startsAt.add(Duration(minutes: duration + 15)))
            ? 'ended'
            : DateTime.now().isBefore(startsAt.subtract(const Duration(minutes: 15)))
                ? 'early'
                : 'open');
    final inWindow = joinState == 'open';
    final canJoin = joinable && !waiting && inWindow;
    final format = appt['care_format'] as String? ?? 'individual';
    final details = [
      trDate('EEE d MMM · h:mm a', startsAt.toLocal()),
      if (kind == 'listening_request') tr('Walk-in'),
      if (format == 'individual') tr('Individual'),
      if (format == 'couples') tr('Couples'),
      if (format == 'family') tr('Family'),
      if (format == 'child' || format == 'teen')
        trx('For ${(appt['dependent'] as Map?)?['name'] ?? 'a child'}', 'ለ${(appt['dependent'] as Map?)?['name'] ?? 'ልጅ'}'),
      if (appt['recipe'] is Map) '${(appt['recipe'] as Map)['title']}',
      switch (appt['session_type']) {
        'chat' => tr('Chat'),
        'audio' || 'voice' => tr('Voice'),
        _ => tr('Video'),
      },
    ].join(' · ');
    final note = (appt['client_note'] as String?)?.trim();
    // One plain word for where the session stands.
    final (label, color) = switch (status) {
      'cancelled' => (tr('Cancelled'), FriendColors.error),
      'completed' => (tr('Completed'), FriendColors.textSecondary),
      'no_show' => (tr('No-show'), FriendColors.error),
      _ when joinState == 'ended' => (tr('Ended'), FriendColors.textSecondary),
      'in_progress' => (tr('In progress'), FriendColors.live),
      _ when joinState == 'open' => (tr('Starting now'), FriendColors.live),
      'pending' => (tr('Pending'), FriendColors.warning),
      'confirmed' => (tr('Booked'), FriendColors.success),
      _ => (status, FriendColors.textSecondary),
    };

    final client = appt['client'] as Map<String, dynamic>?;
    return InkWell(
      // Before it can start, a tap opens what you know about this client.
      onTap: canJoin
          ? () => context.push('/sessions/${appt['id']}/host')
          : client == null
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ClientDetailScreen(user: client, sessionCount: 0),
                  )),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(details, style: theme.textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (note != null && note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '“$note”',
                      style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textPrimary, fontStyle: FontStyle.italic),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (canJoin)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: () => context.push('/sessions/${appt['id']}/host'),
                icon: const Icon(Icons.videocam_rounded, size: 18),
                label: Text(tr('Join')),
              )
            else
              FriendStatusChip(label: label, color: color),
          ],
        ),
      ),
    );
  }
}
