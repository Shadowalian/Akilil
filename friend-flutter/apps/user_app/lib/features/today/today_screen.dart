import 'package:friend_user/l10n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../../l10n/app_locale.dart';
import '../../router.dart';
import '../booking/join_state.dart';
import '../auth/auth_controller.dart';
import '../brand/freud_art.dart';
import '../discovery/pillar_provider.dart';

final _nextAppointmentProvider =
    FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/appointments');
  final list = ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();

  // Upcoming, or happening right now; anything whose room has locked is past.
  final upcoming = <(DateTime, Map<String, dynamic>)>[];
  for (final appt in list) {
    final state = joinStateOf(appt);
    if (state != JoinState.open && state != JoinState.early) continue;
    final when = DateTime.tryParse(appt['scheduled_at'] as String? ?? '');
    if (when == null) continue;
    upcoming.add((when, appt));
  }
  upcoming.sort((a, b) => a.$1.compareTo(b.$1));
  return upcoming.isEmpty ? null : upcoming.first.$2;
});

final _moodStreakProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  try {
    final res = await dio.get<Map<String, dynamic>>(
      '/mood-logs/analytics',
      queryParameters: {'group_by': 'day', 'days': 30},
    );
    final data = res.data;
    final streak = (data?['streak'] as num?)?.toInt();
    if (streak != null && streak > 0) return streak;

    final series =
        (data?['series'] as List? ?? const []).cast<Map<String, dynamic>>();
    if (series.isEmpty) return 0;

    var count = 0;
    for (var i = series.length - 1; i >= 0; i--) {
      final logged = series[i]['count'] as num? ?? series[i]['avg'];
      if (logged == null || (logged is num && logged <= 0)) break;
      count++;
    }
    return count;
  } catch (_) {
    return 0;
  }
});

final _pillarCountsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final slugs = const ['psychiatry', 'cooking', 'spiritual-psychiatry'];
  final counts = <String, int>{};
  for (final slug in slugs) {
    try {
      final res = await dio.get<Map<String, dynamic>>(
        '/professionals',
        queryParameters: {'category': slug},
      );
      final data = res.data?['data'];
      counts[slug] = data is List ? data.length : 0;
    } catch (_) {
      counts[slug] = 0;
    }
  }
  return counts;
});

/// Home: greeting, the next session, a one-tap mood check-in, shortcuts,
/// the three kinds of support, and a quiet way to crisis help.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nextAppt = ref.watch(_nextAppointmentProvider);
    final streak = ref.watch(_moodStreakProvider);
    final pillarCounts = ref.watch(_pillarCountsProvider);
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeControllerProvider);
    final user = ref.watch(currentUserProvider);
    final theme = Theme.of(context);
    final fullName = user?.name.trim() ?? '';
    final firstName = fullName.isNotEmpty ? fullName.split(' ').first : '';
    final greeting = lang == AppLanguage.am ? s.greetingTime() : FriendGreeting.headline();

    return RefreshIndicator(
      color: FriendColors.primary,
      backgroundColor: FriendColors.surface,
      strokeWidth: 2.2,
      edgeOffset: MediaQuery.paddingOf(context).top,
      onRefresh: () async {
        ref.invalidate(_nextAppointmentProvider);
        ref.invalidate(_moodStreakProvider);
        ref.invalidate(_pillarCountsProvider);
        ref.invalidate(platformStatusProvider);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          FriendSceneSliver(
            height: 330 + MediaQuery.textScalerOf(context).scale(62),
            words: 20 + MediaQuery.textScalerOf(context).scale(84),
            lanterns: streak.valueOrNull ?? 0,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trDate('EEEE, d MMMM', DateTime.now()),
                          style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Semantics(
                          header: true,
                          child: Text(
                            firstName.isEmpty ? greeting : '$greeting, $firstName',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineLarge?.copyWith(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FriendIconChip(
                    icon: Icons.notifications_none_rounded,
                    tooltip: s.notifications,
                    onPressed: () => context.push(AppRoutes.notifications),
                  ),
                ],
              ),
            ),
          ),
          FriendSliverContent(
            children: [
          const PlatformNoticeBanner(padding: EdgeInsets.only(bottom: 20)),
          _NextSessionHero(nextAppt: nextAppt),
          const SizedBox(height: FriendLayout.sectionGap),
          _MoodCheckInSection(streak: streak),
          const SizedBox(height: FriendLayout.sectionGap),
          FriendSectionLabel(tr('Shortcuts')),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            // Tall enough for the words, whatever the screen or text size.
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 80 + MediaQuery.textScalerOf(context).scale(46),
            ),
            children: [
              _QuickCard(
                icon: Icons.sensors_rounded,
                color: FriendColors.live,
                title: tr('Live'),
                subtitle: tr('Reflections & cook-alongs'),
                onTap: () => context.push(AppRoutes.live),
              ),
              _QuickCard(
                icon: Icons.groups_2_outlined,
                color: FriendColors.pillarSpiritual,
                title: tr('Group therapy'),
                subtitle: tr('Join open listening circles'),
                onTap: () => context.push(AppRoutes.groups),
              ),
              _QuickCard(
                icon: Icons.family_restroom_rounded,
                color: FriendColors.orange,
                title: tr('Family'),
                subtitle: tr('Book for your child'),
                onTap: () => context.push(AppRoutes.family),
              ),
              _QuickCard(
                icon: Icons.edit_note_rounded,
                color: FriendColors.green,
                title: tr('Worksheets'),
                subtitle: tr('Thought records and calming exercises'),
                onTap: () => context.push(AppRoutes.worksheets),
              ),
            ],
          ),
          const SizedBox(height: FriendLayout.sectionGap),
          _ExploreSupportSection(counts: pillarCounts),
          const SizedBox(height: 24),
          _CrisisRow(onTap: () => context.push(AppRoutes.crisis)),
            ],
          ),
        ],
      ),
    );
  }
}

class _MoodCheckInSection extends ConsumerWidget {
  const _MoodCheckInSection({required this.streak});

  final AsyncValue<int> streak;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final days = streak.valueOrNull ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: FriendSectionLabel(s.howAreYouFeeling)),
            if (days > 0)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  s.dayStreak(days),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: FriendColors.textMuted),
                ),
              ),
          ],
        ),
        CandyCard(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 14),
          child: Row(
            children: [
              for (var i = 0; i < 5; i++)
                Expanded(
                  child: _MoodPill(
                    moodIndex: i,
                    label: s.moodLabel(i),
                    onTap: () => context.push(AppRoutes.moodLog),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Image(image: AssetImage('assets/scene/lantern.webp', package: 'core'), width: 18, excludeFromSemantics: true),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                trx('Each day in a row you check in lights a lantern on the lake.',
                    'በተከታታይ ስሜትዎን በመዘገቡበት በእያንዳንዱ ቀን በሐይቁ ላይ አንድ ፋኖስ ይበራል።'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MoodPill extends StatelessWidget {
  const _MoodPill({required this.moodIndex, required this.label, required this.onTap});

  final int moodIndex;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(FriendRadii.medium),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              FreudArt.moodFace(mood: moodIndex, size: 40),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExploreSupportSection extends ConsumerWidget {
  const _ExploreSupportSection({required this.counts});

  final AsyncValue<Map<String, int>> counts;

  static const _slugs = ['psychiatry', 'spiritual-psychiatry', 'cooking'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final map = counts.valueOrNull ?? const <String, int>{};

    String titleFor(String slug) => switch (slug) {
          'psychiatry' => s.therapyLabel,
          'cooking' => s.chefSessionsLabel,
          _ => s.spiritualCareLabel,
        };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FriendSectionLabel(
          s.exploreSupport,
          action: s.seeAll,
          onAction: () => context.push(AppRoutes.home),
        ),
        FriendListGroup(
          dividerIndent: 72,
          children: [
            for (final slug in _slugs)
              _ExploreRow(
                pillar: AkililPillars.bySlug(slug)!,
                title: titleFor(slug),
                subtitle: (map[slug] ?? 0) > 0 ? s.professionalsAvailable(map[slug]!) : null,
                onTap: () {
                  ref.read(discoverPillarProvider.notifier).state = slug;
                  context.push(AppRoutes.home);
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _ExploreRow extends StatelessWidget {
  const _ExploreRow({required this.pillar, required this.title, required this.subtitle, required this.onTap});

  final AkililPillar pillar;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            FriendIconTile(icon: pillar.icon, color: pillar.color, size: 40),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, size: 22, color: FriendColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _NextSessionHero extends ConsumerWidget {
  const _NextSessionHero({required this.nextAppt});

  final AsyncValue<Map<String, dynamic>?> nextAppt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    return nextAppt.when(
      loading: () => const _CardSpinner(),
      error: (e, st) => _QuietNote(message: s.couldntLoadPros),
      data: (appt) {
        if (appt == null) return const _NoSessionPanel();

        final when = DateTime.parse(appt['scheduled_at'] as String).toLocal();
        final proName = (appt['professional'] as Map<String, dynamic>?)?['name'] as String? ?? tr('Akilil');
        final duration = appt['duration_minutes'] as int? ?? 45;
        final end = when.add(Duration(minutes: duration));
        final until = when.difference(DateTime.now());
        final minsUntil = until.inMinutes;
        final canJoin = joinStateOf(appt) == JoinState.open;
        final opensAt = joinOpensAt(appt);
        final soon = minsUntil <= 15;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FriendSectionLabel(tr('Next session')),
            FriendSkyCard(
              time: when,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: FriendAvatar(size: 44, initials: personInitial(proName, 'A')),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(proName, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(color: Colors.white)),
                            const SizedBox(height: 2),
                            Text(
                              '${trDate('EEE d MMM', when)} · ${trDate('h:mm a', when)} – ${trDate('h:mm a', end)}',
                              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.9), fontFeatures: friendTabular),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 44), // clear of the sun
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(FriendRadii.pill)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (soon) ...[const FriendLivePulse(size: 6, color: FriendColors.accent), const SizedBox(width: 6)],
                        Icon(Icons.schedule_rounded, size: 14, color: Colors.white.withValues(alpha: 0.95)),
                        const SizedBox(width: 6),
                        Flexible(child: Text(
                          until.isNegative ? s.sessionReady : s.startsIn(until.inHours, until.inMinutes.remainder(60).abs()),
                          style: theme.textTheme.labelMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                        )),
                        Flexible(child: Text('  ·  ${s.videoTherapy}', maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelMedium?.copyWith(color: Colors.white.withValues(alpha: 0.85)))),
                      ],
                    ),
                  ),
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
                          onPressed: () => context.push(AppRoutes.appts),
                          child: Text(tr('Manage')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: FriendColors.primaryDeep,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            disabledBackgroundColor: Colors.white.withValues(alpha: 0.88),
                            disabledForegroundColor: FriendColors.textSecondary,
                          ),
                          // One tap straight into the call; locked until 15 min before.
                          onPressed: canJoin ? () => context.push('${AppRoutes.appts}/${appt['id']}/room') : null,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (canJoin) ...[const Icon(Icons.videocam_rounded, size: 18), const SizedBox(width: 6)],
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    canJoin
                                        ? s.join
                                        : trx('Opens ${opensAt == null ? '' : trDate('h:mm a', opensAt)}',
                                            '${opensAt == null ? '' : trDate('h:mm a', opensAt)} ላይ ይከፈታል'),
                                    maxLines: 1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NoSessionPanel extends ConsumerWidget {
  const _NoSessionPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);
    return CandyCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.noSessionBooked, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(s.findListenerPrompt, style: theme.textTheme.bodyMedium?.copyWith(color: FriendColors.textSecondary)),
          const SizedBox(height: 18),
          FriendGlowButton(label: s.findAListener, onPressed: () => context.push(AppRoutes.home)),
        ],
      ),
    );
  }
}

/// Always-present, unobtrusive route to urgent help.
class _CrisisRow extends StatelessWidget {
  const _CrisisRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CandyCard(
      onTap: onTap,
      tint: FriendColors.error,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          const Icon(Icons.support_rounded, size: 22, color: FriendColors.error),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Need to talk to someone now?'), style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(tr('Crisis support, emergency numbers and your safety plan'), style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, size: 22, color: FriendColors.textMuted),
        ],
      ),
    );
  }
}

class _CardSpinner extends StatelessWidget {
  const _CardSpinner();

  @override
  Widget build(BuildContext context) {
    return const CandyCard(
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 22),
          child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
    );
  }
}

class _QuietNote extends StatelessWidget {
  const _QuietNote({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return CandyCard(
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: FriendColors.textSecondary),
      ),
    );
  }
}

/// Shortcut tile on Home.
class _QuickCard extends StatelessWidget {
  const _QuickCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CandyCard(
      onTap: onTap,
      tint: color,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FriendIconTile(icon: icon, color: color, size: 36),
          const Spacer(),
          Text(title, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
