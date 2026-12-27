import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_user/l10n/tr.dart';
import 'package:go_router/go_router.dart';

import '../charts/trend_chart.dart';

/// 1 (very low) to 7 (excellent), in words.
String moodLabel(int mood) => switch (mood) {
      <= 1 => tr('Very low'),
      2 => tr('Low'),
      3 => trx('A bit down', 'ትንሽ ከፋኝ'),
      4 => tr('Okay'),
      5 => tr('Good'),
      6 => trx('Great', 'በጣም ጥሩ'),
      _ => tr('Excellent'),
    };

/// Days with a mood, oldest first.
List<TrendPoint> moodPoints(Map<String, dynamic> analytics) => [
      for (final row in (analytics['series'] as List? ?? const []).cast<Map<String, dynamic>>())
        if ((DateTime.tryParse('${row['date']}'), row['avg']) case (final DateTime day, final num avg))
          (day: day, value: avg.toDouble().clamp(1.0, 7.0)),
    ];

final _moodAnalyticsProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, days) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
    '/mood-logs/analytics',
    queryParameters: {'group_by': days > 90 ? 'week' : 'day', 'days': days},
  );
  return res.data ?? const {};
});

/// Mood over the last month, three months or year.
class MoodAnalyticsScreen extends ConsumerStatefulWidget {
  const MoodAnalyticsScreen({super.key});

  @override
  ConsumerState<MoodAnalyticsScreen> createState() => _MoodAnalyticsScreenState();
}

class _MoodAnalyticsScreenState extends ConsumerState<MoodAnalyticsScreen> {
  static const _ranges = [30, 90, 365];
  int _range = 0;

  @override
  Widget build(BuildContext context) {
    final provider = _moodAnalyticsProvider(_ranges[_range]);
    final theme = Theme.of(context);
    return FriendPageScaffold(
      eyebrow: tr('Insights'),
      title: tr('Mood trends'),
      subtitle: tr('Trends over weeks, not days, are what matter.'),
      onRefresh: () async => ref.invalidate(provider),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FriendSegmented(
            labels: [trx('30 days', '30 ቀን'), trx('3 months', '3 ወር'), trx('1 year', '1 ዓመት')],
            index: _range,
            onChanged: (i) => setState(() => _range = i),
          ),
          const SizedBox(height: 20),
          ref.watch(provider).when(
                loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: FriendLoader()),
                error: (_, _) => FriendEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: trx("Couldn't load your moods", 'ስሜቶችዎን መጫን አልተቻለም'),
                  message: tr('Check your connection and try again.'),
                  ctaLabel: tr('Retry'),
                  onCta: () => ref.invalidate(provider),
                ),
                data: (data) {
                  final points = moodPoints(data);
                  if (points.isEmpty) {
                    return FriendEmptyState(
                      icon: Icons.show_chart,
                      title: tr('Log a few moods to see trends'),
                      message: trx('Every mood you log, here or with a journal entry, shows up on this chart.',
                          'እዚህ ወይም ከማስታወሻዎ ጋር የሚመዘግቡት ስሜት ሁሉ በዚህ ገበታ ላይ ይታያል።'),
                      ctaLabel: tr('Log mood'),
                      onCta: () => context.push('/mood'),
                    );
                  }
                  final avg = ((data['avg'] as num?)?.toDouble() ?? points.last.value).clamp(1.0, 7.0);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CandyCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(trx('On average', 'በአማካይ'), style: theme.textTheme.labelMedium?.copyWith(color: FriendColors.textMuted)),
                            const SizedBox(height: 4),
                            Text(moodLabel(avg.round()), style: theme.textTheme.headlineMedium),
                            Text(
                              trx('${avg.toStringAsFixed(1)} out of 7', '${avg.toStringAsFixed(1)} ከ7'),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      CandyCard(
                        padding: const EdgeInsets.fromLTRB(8, 18, 16, 10),
                        child: TrendChart(
                          points: points,
                          min: 1,
                          max: 7,
                          interval: 3,
                          from: DateTime.tryParse('${data['from']}'),
                          to: DateTime.tryParse('${data['to']}'),
                          axisLabel: (v) => moodLabel(v.round()),
                          describe: (v) => moodLabel(v.round()),
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => context.push('/mood'),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(tr('Log mood')),
                      ),
                    ],
                  );
                },
              ),
        ],
      ),
    );
  }
}
