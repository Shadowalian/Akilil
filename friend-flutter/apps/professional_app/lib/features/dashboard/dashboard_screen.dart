import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../auth/auth_controller.dart';
import '../clients/client_detail_screen.dart';
import 'package:friend_professional/features/sessions/booking_requests.dart';
import '../sessions/booking_request_card.dart';
import '../sessions/session_labels.dart';
import '../shell/pro_stitch_chrome.dart';

final _dashboardProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final now = DateTime.now().toUtc();
  final monthStart = DateTime(now.year, now.month, 1).toUtc();
  final results = await Future.wait([
    dio.get<Map<String, dynamic>>('/professional/appointments', queryParameters: {
      // From local midnight, so today's finished sessions still count.
      'starts_after': DateUtils.dateOnly(DateTime.now()).toUtc().toIso8601String(),
      'ends_before': now.add(const Duration(days: 30)).toIso8601String(),
      'per_page': 50,
    }),
    dio.get<Map<String, dynamic>>('/professional/earnings/summary', queryParameters: {
      'days': 30,
    }),
    dio.get<Map<String, dynamic>>('/me/professional-profile'),
    dio.get<Map<String, dynamic>>('/professional/appointments', queryParameters: {
      'status': 'pending',
    }),
  ]);
  return {
    'appointments': (results[0].data?['data'] as List? ?? const []),
    'earnings_mtd': results[1].data ?? const {},
    'profile': results[2].data?['data'] ?? results[2].data ?? const {},
    'pending': (results[3].data?['data'] as List? ?? const []),
    'month_start': monthStart.toIso8601String(),
  };
});

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleWalkIn(bool value) async {
    try {
      await ref.read(dioProvider).put('/me/professional-profile', data: {'offers_free_listening': value});
      ref.invalidate(_dashboardProvider);
      _toast(value ? tr('Walk-ins are on. Clients can request you now.') : tr('Walk-in paused.'));
    } catch (_) {
      _toast(tr("Couldn't update. Check your connection and try again."));
    }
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
      _toast(apiErrorMessage(e.response?.data, tr("Couldn't update. Check your connection and try again.")));
    }
    // Also after a failure: the client may have cancelled in the meantime.
    if (!mounted) return;
    ref.invalidate(_dashboardProvider);
    ref.read(bookingRequestsProvider.notifier).load();
  }

  void _openDossier(Map<String, dynamic> client, int sessionCount) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ClientDetailScreen(user: client, sessionCount: sessionCount)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_dashboardProvider);
    refreshOnBookingRequests(ref, () => ref.invalidate(_dashboardProvider));
    final user = ref.watch(currentUserProvider);

    Widget filling(Widget child) => SliverFillRemaining(hasScrollBody: false, child: child);

    return RefreshIndicator(
      color: FriendColors.primary,
      backgroundColor: FriendColors.surface,
      edgeOffset: MediaQuery.paddingOf(context).top + 60,
      onRefresh: () async => ref.invalidate(_dashboardProvider),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          FriendSceneSliver(
            height: 250,
            barHeight: 60,
            bar: ProStitchCommandHeader(avatarInitial: user?.name, onAvatarTap: () => context.push('/profile')),
          ),
          const SliverToBoxAdapter(
            child: PlatformNoticeBanner(padding: EdgeInsets.fromLTRB(FriendLayout.horizontal, 12, FriendLayout.horizontal, 0)),
          ),
          async.when(
            loading: () => filling(const FriendLoader()),
            error: (_, __) => filling(FriendEmptyState(
              icon: Icons.cloud_off_outlined,
              title: tr("Couldn't load your day"),
              message: tr('Check your connection and try again.'),
              ctaLabel: tr('Try again'),
              onCta: () => ref.invalidate(_dashboardProvider),
            )),
            data: (data) {
              final upcoming = (data['appointments'] as List).cast<Map<String, dynamic>>();
              final pendingAll = (data['pending'] as List).cast<Map<String, dynamic>>();
              final requests = pendingAll.where(needsAnswer).toList()
                ..sort((a, b) => '${a['scheduled_at']}'.compareTo('${b['scheduled_at']}'));
              final walkIns = requests.where((a) => a['kind'] == 'listening_request').length;
              final earnings = data['earnings_mtd'] as Map<String, dynamic>;
              final profile = data['profile'] as Map<String, dynamic>;
              final offersWalkIn = profile['offers_free_listening'] == true;
              final firstName = proShortName(user?.name ?? '');
              final queue = _consultationQueue(upcoming);
              final day = _today(upcoming);
              final rating = (profile['rating_avg'] as num?)?.toDouble() ?? 0;
              final ratingCount = (profile['rating_count'] as num?)?.toInt() ?? 0;

              return FriendSliverContent(
                    children: [
                      BuddySays(
                        title: firstName.isEmpty ? _greeting() : '${_greeting()}, $firstName',
                        text: _buddyLine(day, queue, walkIns, requests.length),
                        mood: requests.isNotEmpty || (queue.isNotEmpty && sessionJoinState(queue.first) == 'open')
                            ? BuddyMood.cheer
                            : day.total == 0
                                ? BuddyMood.happy
                                : BuddyMood.wave,
                      ),
                      const SizedBox(height: 18),
                      FriendPopIn(
                        index: 1,
                        child: _Counters(
                          today: day.total,
                          earnedCents: (earnings['total_cents'] as num? ?? 0).toDouble(),
                          rating: ratingCount > 0 ? rating : null,
                        ),
                      ),
                      if (day.total > 0) ...[
                        const SizedBox(height: 12),
                        FriendPopIn(index: 2, child: _DayProgress(done: day.done, total: day.total)),
                      ],
                      if (requests.isNotEmpty) ...[
                        const SizedBox(height: FriendLayout.sectionGap),
                        FriendSectionLabel(trx('Waiting for your answer', 'ምላሽዎን የሚጠብቁ')),
                        for (final a in requests) BookingRequestCard(key: ValueKey('request-${a['id']}'), appt: a, onAnswer: _respond),
                      ],
                      const SizedBox(height: 28),
                      FriendPopIn(
                        index: 3,
                        child: _QueueSection(
                          queue: queue,
                          onLaunchMeet: (id) => context.push('/sessions/$id/host'),
                          onDossier: _openDossier,
                          onAll: () => context.go('/sessions'),
                          onHours: () => context.go('/availability'),
                        ),
                      ),
                      const SizedBox(height: 28),
                      FriendPopIn(index: 4, child: _WalkInCard(enabled: offersWalkIn, onChanged: _toggleWalkIn)),
                      const SizedBox(height: 28),
                      FriendSectionLabel(tr('Shortcuts')),
                      const FriendPopIn(index: 5, child: _Shortcuts()),
                    ],
              );
            },
          ),
        ],
      ),
    );
  }
}

String _greeting() {
  final h = DateTime.now().hour;
  if (h < 12) return tr('Good morning');
  if (h < 17) return tr('Good afternoon');
  return tr('Good evening');
}

/// Today's sessions that count, and how many are already behind you.
({int total, int done}) _today(List<Map<String, dynamic>> appts) {
  final now = DateTime.now();
  final today = appts.where((a) {
    if (const {'cancelled', 'declined', 'no_show'}.contains(a['status']) || a['awaiting_professional'] == true) return false;
    final when = sessionStart(a);
    return when != null && DateUtils.isSameDay(when, now);
  });
  return (total: today.length, done: today.where((a) => !isUpcomingSession(a)).length);
}

/// What the buddy has to say: the most useful thing right now.
String _buddyLine(({int total, int done}) day, List<Map<String, dynamic>> queue, int walkIns, int requests) {
  if (walkIns > 0) return trx('Someone would like to talk to you right now.', 'አሁን ሊያነጋግርዎት የሚፈልግ ሰው አለ።');
  if (requests > 0) return trx('Someone asked for a free session. Accept or decline it below.', 'ነጻ ቆይታ ተጠይቀዋል። ከታች ይቀበሉ ወይም አይቀበሉ።');
  if (queue.isNotEmpty) {
    final next = queue.first;
    final name = (next['client'] as Map?)?['name'] as String? ?? tr('Client');
    final start = sessionStart(next)!;
    if (sessionJoinState(next) == 'open') return trx('The room for $name is open. You can start.', 'የ$name ክፍል ተከፍቷል። መጀመር ይችላሉ።');
    if (DateUtils.isSameDay(start, DateTime.now())) {
      return trx('$name is next, at ${trDate('h:mm a', start)}.', 'ቀጣዩ $name ነው፣ ${trDate('h:mm a', start)}።');
    }
  }
  if (day.total > 0) return trx('All done for today. Well done!', 'የዛሬው ሁሉ ተጠናቋል። ጎበዝ!');
  return trx('Nothing booked today. Enjoy the calm!', 'ዛሬ የተያዘ ነገር የለም። ይረፉ!');
}

List<Map<String, dynamic>> _consultationQueue(List<Map<String, dynamic>> appts) {
  // Upcoming or happening now; a session whose room has locked drops off.
  return appts.where(isUpcomingSession).toList()
    ..sort((a, b) => DateTime.parse(a['scheduled_at'] as String).compareTo(DateTime.parse(b['scheduled_at'] as String)));
}

String _shortMoney(double major) =>
    major >= 10000 ? '${(major / 1000).toStringAsFixed(1)}k' : major.toStringAsFixed(0);

class _Counters extends StatelessWidget {
  const _Counters({required this.today, required this.earnedCents, required this.rating});

  final int today;
  final double earnedCents;
  final double? rating;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    Widget tile(IconData icon, Color color, Widget value, String label, {VoidCallback? onTap}) => Expanded(
          child: FriendChunky(
            onTap: onTap,
            raised: true,
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 24, color: color),
                    const SizedBox(width: 5),
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: value)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.labelSmall),
              ],
            ),
          ),
        );
    final style = theme.headlineMedium?.copyWith(fontFeatures: friendTabular);
    return Row(
      children: [
        tile(Icons.videocam_rounded, FriendColors.aqua, FriendCountUp(value: today.toDouble(), format: (v) => '${v.round()}', style: style), tr('Today'),
            onTap: () => context.go('/sessions')),
        const SizedBox(width: 10),
        tile(Icons.savings_rounded, FriendColors.orange, FriendCountUp(value: earnedCents / 100, format: _shortMoney, style: style),
            trx('ETB, 30 days', 'ብር፣ 30 ቀናት'), onTap: () => context.push('/earnings')),
        const SizedBox(width: 10),
        tile(
          Icons.star_rounded,
          FriendColors.accent,
          rating == null ? Text('–', style: style) : FriendCountUp(value: rating!, format: (v) => v.toStringAsFixed(1), style: style),
          tr('Rating'),
          onTap: () => context.push('/care-settings'),
        ),
      ],
    );
  }
}

class _DayProgress extends StatelessWidget {
  const _DayProgress({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return CandyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(trx("Today's sessions", 'የዛሬ ቆይታዎች'), style: theme.titleMedium)),
              Text('$done / $total', style: theme.titleMedium?.copyWith(color: FriendColors.greenDeep, fontFeatures: friendTabular)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: FriendProgressBar(value: done / total)),
              const SizedBox(width: 10),
              Icon(Icons.emoji_events_rounded, size: 28, color: done == total ? FriendColors.accent : FriendColors.borderStrong),
            ],
          ),
        ],
      ),
    );
  }
}

/// Four big colourful doors.
class _Shortcuts extends ConsumerWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadMessagesProvider);
    Widget door(IconData icon, String label, Color color, VoidCallback onTap, {int badge = 0}) => Expanded(
          child: FriendChunky(
            onTap: onTap,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Badge(
                  isLabelVisible: badge > 0,
                  label: Text('$badge'),
                  largeSize: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FriendIconTile(icon: icon, color: color, size: 48),
                ),
                const SizedBox(height: 12),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
          ),
        );
    return Column(
      children: [
        Row(children: [
          door(Icons.people_rounded, tr('Clients'), FriendColors.lavender, () => context.push('/clients')),
          const SizedBox(width: 12),
          door(Icons.chat_bubble_rounded, tr('Messages'), FriendColors.aqua, () => context.push('/messages'), badge: unread),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          door(Icons.savings_rounded, tr('Earnings'), FriendColors.green, () => context.push('/earnings')),
          const SizedBox(width: 12),
          door(Icons.sensors_rounded, tr('Go live'), FriendColors.live, () => context.push('/live')),
        ]),
      ],
    );
  }
}

class _WalkInCard extends StatelessWidget {
  const _WalkInCard({required this.enabled, required this.onChanged});

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CandyCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
      tint: enabled ? FriendColors.green : null,
      child: Row(
        children: [
          FriendIconTile(icon: Icons.waving_hand_rounded, size: 46, color: enabled ? FriendColors.green : FriendColors.accent),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Available for walk-ins'), style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  enabled
                      ? tr('On: clients can ask you for a short, free listening session right now. You accept or decline each one.')
                      : tr('A walk-in is a short, free, unscheduled chat with someone who needs to talk now. Turn on when you have time.'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Switch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _QueueSection extends StatelessWidget {
  const _QueueSection({required this.queue, required this.onLaunchMeet, required this.onDossier, required this.onAll, required this.onHours});

  final List<Map<String, dynamic>> queue;
  final void Function(String id) onLaunchMeet;
  final void Function(Map<String, dynamic> client, int count) onDossier;
  final VoidCallback onAll;
  final VoidCallback onHours;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FriendSectionLabel(tr('Up next'), action: queue.length > 1 ? tr('All sessions') : null, onAction: onAll),
        if (queue.isEmpty)
          CandyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const AkililBuddy(size: 76, mood: BuddyMood.sleepy),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('No upcoming consultations'), style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 2),
                          Text(tr('Bookings from clients will appear here.'), style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                FriendGlowButton(label: trx('Check my hours', 'ሰዓቶቼን አሳይ'), icon: Icons.calendar_month_rounded, onPressed: onHours),
              ],
            ),
          )
        else ...[
          _ActiveQueueCard(appt: queue.first, onLaunchMeet: onLaunchMeet, onDossier: onDossier),
          if (queue.length > 1) ...[
            const SizedBox(height: 22),
            _SessionPath(queue: queue.skip(1).take(5).toList(), onDossier: onDossier),
          ],
        ],
      ],
    );
  }
}

/// The sessions after the next one, as stops along a winding path.
class _SessionPath extends StatelessWidget {
  const _SessionPath({required this.queue, required this.onDossier});

  final List<Map<String, dynamic>> queue;
  final void Function(Map<String, dynamic> client, int count) onDossier;

  static const _row = 96.0;
  static const _node = 66.0;
  static double _x(int i) => const [0.0, 34.0, 52.0, 34.0, 0.0][i % 5];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return CustomPaint(
      painter: _PathPainter(queue.length),
      child: Column(
        children: [
          for (var i = 0; i < queue.length; i++)
            SizedBox(
              height: _row,
              child: Builder(builder: (context) {
                final a = queue[i];
                final client = (a['client'] as Map<String, dynamic>?) ?? const {};
                final name = client['name'] as String? ?? tr('Client');
                final color = FriendColors.vivid[i % FriendColors.vivid.length];
                final start = sessionStart(a)!;
                return Row(
                  children: [
                    SizedBox(width: _x(i)),
                    FriendChunky(
                      onTap: () => onDossier(client, 1),
                      semanticLabel: name,
                      color: color,
                      border: null,
                      lip: 6,
                      radius: _node,
                      child: SizedBox(
                        width: _node,
                        height: _node - 6,
                        child: Center(
                          child: Text(personInitial(name), style: theme.headlineMedium?.copyWith(color: Colors.white)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: theme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(sessionWhen(start), style: theme.bodySmall?.copyWith(color: FriendColors.primary, fontWeight: FontWeight.w800)),
                          Text('${sessionFormat(a)} · ${sessionMedium(a)}', style: theme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ),
        ],
      ),
    );
  }
}

/// Dots linking the stops of [_SessionPath].
class _PathPainter extends CustomPainter {
  const _PathPainter(this.count);
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = FriendColors.borderStrong;
    Offset stop(int i) => Offset(_SessionPath._x(i) + _SessionPath._node / 2, _SessionPath._row * (i + 0.5));
    for (var i = 0; i < count - 1; i++) {
      for (final t in const [0.42, 0.5, 0.58]) {
        canvas.drawCircle(Offset.lerp(stop(i), stop(i + 1), t)!, 3.5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.count != count;
}

class _ActiveQueueCard extends StatelessWidget {
  const _ActiveQueueCard({required this.appt, required this.onLaunchMeet, required this.onDossier});

  final Map<String, dynamic> appt;
  final void Function(String id) onLaunchMeet;
  final void Function(Map<String, dynamic> client, int count) onDossier;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final startsAt = DateTime.parse(appt['scheduled_at'] as String).toLocal();
    final guest = (appt['client'] as Map<String, dynamic>?) ?? const {};
    final name = guest['name'] as String? ?? tr('Client');
    final id = '${appt['id']}';
    final duration = (appt['duration_minutes'] as num?)?.toInt() ?? 50;
    final mins = startsAt.difference(DateTime.now()).inMinutes;
    final soon = mins <= 15;
    final canStart = sessionJoinState(appt) == 'open';
    final opensAt = DateTime.tryParse(appt['join_opens_at'] as String? ?? '')?.toLocal() ??
        startsAt.subtract(const Duration(minutes: 15));
    final note = (appt['client_note'] as String?)?.trim();

    final white70 = Colors.white.withValues(alpha: 0.85);
    return FriendSkyCard(
      time: startsAt,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: FriendAvatar(size: 52, initials: personInitial(name)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: theme.textTheme.titleLarge?.copyWith(color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(
                      '${sessionFormat(appt)} · ${sessionMedium(appt)} · ${trx('$duration min', '$duration ደቂቃ')}',
                      style: theme.textTheme.bodySmall?.copyWith(color: white70),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 44), // clear of the sun
            ],
          ),
          const SizedBox(height: 12),
          Container(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(FriendRadii.pill)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (soon)
                    const FriendLivePulse(size: 7, color: FriendColors.accent)
                  else
                    const Icon(Icons.schedule_rounded, size: 14, color: Colors.white),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${sessionWhen(startsAt)} · ${sessionCountdown(startsAt)}',
                      style: theme.textTheme.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(FriendRadii.medium)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Client note'), style: theme.textTheme.labelSmall?.copyWith(color: white70)),
                  const SizedBox(height: 2),
                  Text(note, style: theme.textTheme.bodySmall?.copyWith(color: Colors.white), maxLines: 3, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.transparent,
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.6), width: 2),
                  ).merge(friendChunkyStyle(lipColor: Colors.white.withValues(alpha: 0.35))),
                  onPressed: () => onDossier(guest, 1),
                  child: Text(tr('Client record')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: FriendColors.primaryDeep,
                    disabledBackgroundColor: Colors.white.withValues(alpha: 0.85),
                    disabledForegroundColor: FriendColors.textSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  // Opens 15 minutes before, like the client's Join.
                  onPressed: canStart ? () => onLaunchMeet(id) : null,
                  icon: Icon(canStart ? Icons.videocam_rounded : Icons.lock_clock_outlined, size: 18),
                  label: Text(canStart ? tr('Start') : tr('Not open yet')),
                ),
              ),
            ],
          ),
          if (!canStart) ...[
            const SizedBox(height: 10),
            Text(
              trx('The room opens ${sessionWhen(opensAt)}', 'ክፍሉ የሚከፈተው፦ ${sessionWhen(opensAt)}'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: white70),
            ),
          ],
        ],
      ),
    );
  }
}
