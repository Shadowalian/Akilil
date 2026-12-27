import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/features/clients/client_detail_screen.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import 'booking_request_card.dart';
import 'booking_requests.dart';
import 'session_labels.dart';

final _sessionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/professional/appointments', queryParameters: {'per_page': 100});
  return ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
});

class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  int _tab = 0;

  void _toast(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _respond(Map<String, dynamic> appt, bool accept) async {
    final id = appt['id'];
    try {
      await ref.read(dioProvider).post('/appointments/$id/${accept ? 'accept' : 'decline'}');
      if (!mounted) return;
      if (!accept) {
        _toast(tr('Request declined.'));
      } else if (appt['kind'] == 'listening_request') {
        context.push('/sessions/$id/host');
      } else {
        _toast(trx('Accepted. The client has been told.', 'ተቀብለዋል። ለደንበኛው ተነግሯል።'));
      }
    } on DioException catch (e) {
      _toast(apiErrorMessage(e.response?.data, tr('Failed')));
    }
    // Also after a failure: the client may have cancelled in the meantime.
    if (!mounted) return;
    ref.invalidate(_sessionsProvider);
    ref.read(bookingRequestsProvider.notifier).load();
  }

  /// The only way out of a paid session: the client gets everything back.
  Future<void> _cancel(Map<String, dynamic> appt) async {
    final cents = (appt['price_cents'] as num?) ?? 0;
    final money = formatMoney(cents, appt['currency'] as String?);
    final name = (appt['client'] as Map?)?['name'] as String? ?? tr('Client');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(trx('Cancel this session?', 'ይህን ቆይታ ይሰርዙት?')),
        content: Text(cents > 0
            ? trx('$name paid $money. All of it goes back to their wallet, and you earn nothing from this session.',
                '$name $money ከፍለዋል። ሙሉ ገንዘቡ ወደ ቦርሳቸው ይመለሳል፤ ከዚህ ቆይታም ምንም ገቢ አያገኙም።')
            : trx('$name will be told that it is off.', 'መሰረዙ ለ$name ይነገራቸዋል።')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(trx('Keep', 'ይቆይ'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FriendColors.error, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(cents > 0 ? trx('Cancel and refund', 'ሰርዝና ገንዘቡን መልስ') : trx('Cancel session', 'ቆይታውን ሰርዝ')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(dioProvider).put('/appointments/${appt['id']}/cancel');
      _toast(cents > 0 ? trx('Cancelled. $money was refunded.', 'ተሰርዟል። $money ተመልሷል።') : trx('Session cancelled.', 'ቆይታው ተሰርዟል።'));
    } on DioException catch (e) {
      _toast(apiErrorMessage(e.response?.data, tr('Failed')));
    }
    if (mounted) ref.invalidate(_sessionsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_sessionsProvider);
    refreshOnBookingRequests(ref, () => ref.invalidate(_sessionsProvider));
    return Scaffold(
      appBar: AppBar(
        titleSpacing: FriendLayout.horizontal,
        title: Text(tr('Sessions')),
        actions: [
          FriendIconChip(icon: Icons.refresh_rounded, tooltip: tr('Refresh'), onPressed: () => ref.invalidate(_sessionsProvider)),
          const SizedBox(width: FriendLayout.horizontal),
        ],
      ),
      body: async.when(
        loading: () => const FriendLoader(),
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
          final requests = list.where(needsAnswer).toList()..sort((a, b) => '${a['scheduled_at']}'.compareTo('${b['scheduled_at']}'));
          // Soonest first. The server sends the newest booking time first.
          final upcoming = list.where((a) => isUpcomingSession(a)).toList()
            ..sort((a, b) => '${a['scheduled_at']}'.compareTo('${b['scheduled_at']}'));
          final past = list.where((a) => !needsAnswer(a) && !isUpcomingSession(a)).toList();

          return RefreshIndicator(
            color: FriendColors.primary,
            backgroundColor: FriendColors.surface,
            onRefresh: () async => ref.invalidate(_sessionsProvider),
            child: FriendContentWidth(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 8, FriendLayout.horizontal, 32),
                children: [
                  if (requests.isNotEmpty) ...[
                    FriendSectionLabel(trx('Waiting for your answer', 'ምላሽዎን የሚጠብቁ')),
                    for (final a in requests) BookingRequestCard(key: ValueKey('request-${a['id']}'), appt: a, onAnswer: _respond),
                    const SizedBox(height: 16),
                  ],
                  FriendSegmented(
                    labels: ['${tr('Upcoming')} · ${upcoming.length}', tr('Past')],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                  const SizedBox(height: 18),
                  if (_tab == 0 && upcoming.isEmpty)
                    FriendEmptyState(
                      icon: Icons.event_available_outlined,
                      title: tr('Nothing scheduled.'),
                      message: tr('Bookings from clients will appear here.'),
                    )
                  else if (_tab == 1 && past.isEmpty)
                    FriendEmptyState(icon: Icons.history_rounded, title: trx('No past sessions yet', 'እስካሁን ያለፈ ቆይታ የለም'))
                  else
                    for (final (i, a) in (_tab == 0 ? upcoming : past.take(20)).indexed)
                      Padding(
                        key: ValueKey('$_tab-${a['id']}'),
                        padding: const EdgeInsets.only(bottom: 12),
                        child: FriendPopIn(index: i, child: _ApptTile(appt: a, joinable: _tab == 0, onCancel: () => _cancel(a))),
                      ),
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
  const _ApptTile({required this.appt, required this.onCancel, this.joinable = true});
  final Map<String, dynamic> appt;
  final bool joinable;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startsAt = sessionStart(appt);
    final guest = (appt['client'] as Map<String, dynamic>?) ?? const {};
    final name = guest['name'] as String? ?? tr('Guest');
    final minutes = (appt['duration_minutes'] as num?)?.toInt() ?? 50;
    final canJoin = joinable && sessionJoinState(appt) == 'open';
    final details = [sessionFormat(appt), sessionMedium(appt), trx('$minutes min', '$minutes ደቂቃ')].join(' · ');
    final note = (appt['client_note'] as String?)?.trim();
    final (label, color) = sessionStatus(appt);

    final client = appt['client'] as Map<String, dynamic>?;
    void openClient() => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ClientDetailScreen(user: client!, sessionCount: 0),
        ));
    return FriendChunky(
      // Before it can start, a tap opens what you know about this client.
      onTap: canJoin
          ? () => context.push('/sessions/${appt['id']}/host')
          : client == null
              ? null
              : openClient,
      color: canJoin ? Color.alphaBlend(FriendColors.aqua.withValues(alpha: 0.08), FriendColors.surface) : FriendColors.surface,
      border: canJoin ? FriendColors.aqua : FriendColors.border,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (startsAt != null) _DateTile(date: startsAt, muted: !joinable),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    if (startsAt != null)
                      Text(
                        joinable ? sessionWhen(startsAt) : trDate('EEE d MMM, h:mm a', startsAt),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: joinable ? FriendColors.primary : FriendColors.textPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    Text(details, style: theme.textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (!canJoin) ...[const SizedBox(height: 8), FriendStatusChip(label: label, color: color)],
                  ],
                ),
              ),
            ],
          ),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: FriendColors.recessed, borderRadius: BorderRadius.circular(14)),
              child: Text('“$note”', style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textPrimary), maxLines: 3, overflow: TextOverflow.ellipsis),
            ),
          ],
          if (canJoin) ...[
            const SizedBox(height: 14),
            FriendGlowButton(
              label: tr('Join'),
              icon: Icons.videocam_rounded,
              onPressed: () => context.push('/sessions/${appt['id']}/host'),
            ),
          ],
          if (joinable && appt['status'] == 'confirmed')
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: FriendColors.error),
                onPressed: onCancel,
                child: Text(((appt['price_cents'] as num?) ?? 0) > 0 ? trx('Cancel and refund', 'ሰርዝና ገንዘቡን መልስ') : tr('Cancel')),
              ),
            ),
        ],
      ),
    );
  }
}

/// A little tear-off calendar page.
class _DateTile extends StatelessWidget {
  const _DateTile({required this.date, required this.muted});

  final DateTime date;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final color = muted ? FriendColors.textMuted : FriendColors.aqua;
    return ExcludeSemantics(
      child: Container(
        width: 58,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: FriendColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color, width: 2),
        ),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: color,
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                trDate('MMM', date),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.clip,
                softWrap: false,
                style: theme.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w900),
              ),
            ),
            Text('${date.day}', style: theme.headlineMedium?.copyWith(height: 1.35)),
          ],
        ),
      ),
    );
  }
}
