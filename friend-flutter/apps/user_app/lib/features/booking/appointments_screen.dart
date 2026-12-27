import 'package:friend_user/l10n/tr.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';
import '../auth/auth_controller.dart';
import '../messaging/conversations_screen.dart';
import 'join_state.dart';
import 'rate_session.dart';

final _appointmentsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/appointments', queryParameters: {'per_page': 100});
  return ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
});

class AppointmentsScreen extends ConsumerWidget {
  const AppointmentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apptsAsync = ref.watch(_appointmentsProvider);

    Widget scroll(List<Widget> children) => RefreshIndicator(
          color: FriendColors.primary,
          backgroundColor: FriendColors.surface,
          onRefresh: () async => ref.invalidate(_appointmentsProvider),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              // Opened from Profile (not the tab bar): offer the way back.
              if (Navigator.of(context).canPop())
                const Padding(
                  padding: EdgeInsets.fromLTRB(FriendLayout.horizontal - 12, 8, 0, 0),
                  child: Align(alignment: Alignment.centerLeft, child: FriendBackButton()),
                )
              else
                const SizedBox(height: 16),
              FriendPageHeader(
                eyebrow: '',
                title: tr('Your sessions'),
                subtitle: tr('Everything you have booked, in one place.'),
              ),
              ...children,
            ],
          ),
        );

    return FriendTabScaffold(
      body: apptsAsync.when(
        loading: () => scroll(const [
          Padding(
            padding: EdgeInsets.only(top: 80),
            child: FriendLoader(),
          ),
        ]),
        error: (e, _) => scroll([
          FriendEmptyState(
            icon: Icons.cloud_off_outlined,
            title: tr("Couldn't load sessions"),
            message: tr('Pull to refresh or try again shortly.'),
            ctaLabel: tr('Try again'),
            onCta: () => ref.invalidate(_appointmentsProvider),
          ),
        ]),
        data: (list) {
          if (list.isEmpty) {
            return scroll([
              FriendEmptyState(
                icon: Icons.event_available_outlined,
                title: tr('No sessions yet'),
                message: tr('Discover someone who feels right.'),
                ctaLabel: tr('Find someone'),
                onCta: () => context.go('/'),
              ),
            ]);
          }

          final now = DateTime.now();
          DateTime whenOf(Map<String, dynamic> a) =>
              DateTime.tryParse(a['scheduled_at'] as String? ?? '')?.toLocal() ?? now;
          // Once the room has locked, a session belongs to the past.
          bool isUpcoming(Map<String, dynamic> a) {
            final state = joinStateOf(a);
            if (state == JoinState.open || state == JoinState.early) return true;
            // Still waiting for the professional's answer. A walk-in is dated the minute it was sent.
            final grace = Duration(hours: a['kind'] == 'listening_request' ? 1 : 0);
            return awaitsProfessional(a) && whenOf(a).isAfter(now.subtract(grace));
          }

          final upcoming = list.where(isUpcoming).toList()..sort((a, b) => whenOf(a).compareTo(whenOf(b)));
          final past = list.where((a) => !isUpcoming(a)).toList()..sort((a, b) => whenOf(b).compareTo(whenOf(a)));

          return scroll([
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: FriendLayout.horizontal),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FriendSectionLabel(tr('Upcoming')),
                  if (upcoming.isEmpty)
                    CandyCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              tr('Nothing booked. When you book a session it shows up here.'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          TextButton(onPressed: () => context.go('/'), child: Text(tr('Find someone'))),
                        ],
                      ),
                    )
                  else
                    for (var i = 0; i < upcoming.length; i++) ...[
                      _UpcomingCard(appt: upcoming[i], featured: i == 0),
                      const SizedBox(height: 12),
                    ],
                  if (past.isNotEmpty) ...[
                    const SizedBox(height: FriendLayout.sectionGap - 12),
                    FriendSectionLabel(tr('Past')),
                    FriendListGroup(
                      dividerIndent: 16,
                      children: [for (final a in past) _PastRow(appt: a)],
                    ),
                  ],
                ],
              ),
            ),
          ]);
        },
      ),
    );
  }
}

bool _canJoin(Map<String, dynamic> appt) => joinStateOf(appt) == JoinState.open;

class _UpcomingCard extends ConsumerWidget {
  const _UpcomingCard({required this.appt, required this.featured});

  final Map<String, dynamic> appt;
  final bool featured;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Cancel this session?')),
        content: Text(((appt['price_cents'] as num?) ?? 0) > 0
            ? tr('Refund policy may apply.')
            : trx('This session is free, so there is nothing to pay.', 'ይህ ቆይታ ነጻ ስለሆነ የሚከፈል ነገር የለም።')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(tr('Keep'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FriendColors.error, minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Cancel session')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(dioProvider).put('/appointments/${appt['id']}/cancel');
      ref.invalidate(_appointmentsProvider);
    } on DioException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorMessage(e.response?.data, tr("Couldn't cancel. Check your connection and try again.")))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheduledAt = DateTime.parse(appt['scheduled_at'] as String).toLocal();
    final status = appt['status'] as String? ?? 'pending';
    final pro = appt['professional'] as Map<String, dynamic>?;
    final proName = '${pro?['name'] ?? tr('Listener')}';
    final duration = (appt['duration_minutes'] as num?)?.toInt() ?? 45;
    final proUserId = (appt['professional_user_id'] as num?)?.toInt();
    final waitingAccept = awaitsProfessional(appt);
    final canJoin = _canJoin(appt);
    final end = scheduledAt.add(Duration(minutes: duration));
    final id = appt['id'];

    return CandyCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DateBadge(date: scheduledAt),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(proName, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(
                      '${trDate('h:mm a', scheduledAt)} – ${trDate('h:mm a', end)}',
                      style: theme.textTheme.bodySmall?.copyWith(fontFeatures: friendTabular),
                    ),
                    if (_careLine(appt) case final line?) ...[
                      const SizedBox(height: 2),
                      Text(line, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              _StatusBadge(status: waitingAccept ? 'awaiting' : status),
            ],
          ),
          if (appt['recipe'] is Map) ...[
            const SizedBox(height: 12),
            _RecipeNudge(appt: appt),
          ],
          const SizedBox(height: 14),
          // One tap straight into the call. Before it opens, a quiet lock.
          if (canJoin)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FriendGlowButton(
                label: tr('Join session'),
                icon: Icons.videocam_rounded,
                expanded: true,
                onPressed: () => context.push('/appointments/$id/room'),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  waitingAccept
                      ? trx('Waiting for $proName to accept. We will tell you.', '$proName እስኪቀበሉ በመጠበቅ ላይ። እናሳውቅዎታለን።')
                      : canJoin
                          ? tr('You can join now.')
                          : trx('Opens at ${trDate('h:mm a', joinOpensAt(appt) ?? scheduledAt)}, 15 min before',
                              'ከ15 ደቂቃ በፊት፣ ${trDate('h:mm a', joinOpensAt(appt) ?? scheduledAt)} ላይ ይከፈታል'),
                  style: theme.textTheme.labelSmall,
                ),
              ),
              if (proUserId != null)
                IconButton(
                  tooltip: trx('Message $proName', 'ለ$proName ይጻፉ'),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, color: FriendColors.primary),
                  onPressed: () => openConversationWith(context, ref, proUserId),
                ),
              if (status == 'pending' || status == 'confirmed')
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: FriendColors.error),
                  onPressed: () => _cancel(context, ref),
                  child: Text(tr('Cancel')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Day-of-month badge on session cards, in the light of the session's hour.
class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(gradient: SkyLight.of(date.toLocal()).card, borderRadius: BorderRadius.circular(FriendRadii.medium)),
      child: Column(
        children: [
          Text(trDate('MMM', date), style: theme.textTheme.labelSmall?.copyWith(color: Colors.white)),
          Text('${date.toLocal().day}', style: theme.textTheme.titleLarge?.copyWith(height: 1.1, color: Colors.white, fontFeatures: friendTabular)),
          Text(trDate('EEE', date), style: theme.textTheme.labelSmall?.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}

class _PastRow extends ConsumerWidget {
  const _PastRow({required this.appt});

  final Map<String, dynamic> appt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheduledAt = DateTime.parse(appt['scheduled_at'] as String).toLocal();
    final status = appt['status'] as String? ?? 'completed';
    final pro = appt['professional'] as Map<String, dynamic>?;
    final proName = '${pro?['name'] ?? tr('Listener')}';
    final proProfileId = pro?['profile_id'] ?? pro?['professional_profile_id'];
    final proUserId = (appt['professional_user_id'] as num?)?.toInt();
    final rating = ((appt['review'] as Map?)?['rating'] as num?)?.toInt();
    // Only the person who booked can rate, once.
    final canRate = status == 'completed' && rating == null && appt['user_id'] == ref.watch(currentUserProvider)?.id;

    Future<void> rate() async {
      final id = (appt['id'] as num).toInt();
      if (!await rateSession(context, appointmentId: id, name: proName) || !context.mounted) return;
      ref.invalidate(_appointmentsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(trx('Thank you for telling us.', 'ስለነገሩን እናመሰግናለን።'))),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(proName, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  [
                    trDate('EEE d MMM · h:mm a', scheduledAt),
                    if (status == 'cancelled')
                      appt['confirmed_at'] == null && appt['cancelled_by_professional'] == true ? tr('Declined') : tr('Cancelled'),
                    if (((appt['refunded_cents'] as num?) ?? 0) > 0)
                      trx('${formatMoney(appt['refunded_cents'] as num, appt['currency'] as String?)} refunded',
                          '${formatMoney(appt['refunded_cents'] as num, appt['currency'] as String?)} ተመልሷል'),
                    if (awaitsProfessional(appt)) trx('Not answered', 'ምላሽ አላገኘም'),
                    if (status == 'no_show') trx('Missed', 'አልተካሄደም'),
                    if (status != 'cancelled' && status != 'completed' && joinStateOf(appt) == JoinState.ended) trx('Ended', 'አብቅቷል'),
                    if (rating != null) trx('You gave $rating of 5', '$rating ከ5 ሰጥተዋል'),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                if (canRate)
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
                    onPressed: rate,
                    icon: const Icon(Icons.star_border_rounded, size: 20),
                    label: Text(trx('Rate this session', 'ለቆይታው ደረጃ ይስጡ')),
                  ),
              ],
            ),
          ),
          if (proUserId != null)
            IconButton(
              tooltip: trx('Message $proName', 'ለ$proName ይጻፉ'),
              icon: const Icon(Icons.chat_bubble_outline_rounded, color: FriendColors.primary),
              onPressed: () => openConversationWith(context, ref, proUserId),
            ),
          if (proProfileId != null)
            TextButton(onPressed: () => context.push('/pros/$proProfileId'), child: Text(tr('Book again'))),
        ],
      ),
    );
  }
}

/// "Couples session · with Dawit" / "For Abel" — who a session is for.
String? _careLine(Map<String, dynamic> appt) {
  final format = appt['care_format'] as String? ?? 'individual';
  final dependent = appt['dependent'] as Map?;
  final others = ((appt['participants'] as List?) ?? const []).map((p) => (p as Map)['name']).join(', ');
  final label = switch (format) {
    'couples' => tr('Couples session'),
    'family' => tr('Family session'),
    'child' || 'teen' => trx('For ${dependent?['name'] ?? 'your child'}', 'ለ${dependent?['name'] ?? 'ልጅዎ'}'),
    _ => null,
  };
  if (label == null) return null;
  return others.isEmpty ? label : trx('$label · with $others', '$label · ከ$others ጋር');
}

/// Cooking sessions: get the ingredients, then confirm.
class _RecipeNudge extends StatelessWidget {
  const _RecipeNudge({required this.appt});
  final Map<String, dynamic> appt;

  @override
  Widget build(BuildContext context) {
    final recipe = appt['recipe'] as Map;
    final ready = appt['ingredients_confirmed_at'] != null;
    final color = ready ? FriendColors.success : FriendColors.pillarCooking;
    return Material(
      color: Color.alphaBlend(color.withValues(alpha: 0.08), FriendColors.surface),
      borderRadius: BorderRadius.circular(FriendRadii.medium),
      child: InkWell(
        borderRadius: BorderRadius.circular(FriendRadii.medium),
        onTap: () => context.push('/recipes/${recipe['id']}?appointment=${appt['id']}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(ready ? Icons.check_circle_rounded : Icons.shopping_basket_outlined, size: 18, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  ready
                      ? trx('Ingredients ready · ${recipe['title']}', 'ግብዓቶቹ ተዘጋጅተዋል · ${recipe['title']}')
                      : trx('Get your ingredients · ${recipe['title']}', 'ግብዓቶቹን ያዘጋጁ · ${recipe['title']}'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: FriendColors.textPrimary),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 18, color: FriendColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      'confirmed' => (FriendColors.success, tr('Confirmed')),
      'pending' => (FriendColors.warning, tr('Pending')),
      'awaiting' => (FriendColors.warning, trx('Waiting', 'በመጠበቅ ላይ')),
      'in_progress' => (FriendColors.live, tr('In progress')),
      'cancelled' => (FriendColors.error, tr('Cancelled')),
      'completed' => (FriendColors.textSecondary, tr('Done')),
      _ => (FriendColors.textSecondary, status),
    };
    return FriendStatusChip(label: label, color: color);
  }
}
