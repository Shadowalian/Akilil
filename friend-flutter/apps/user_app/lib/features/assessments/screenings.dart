import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_user/l10n/tr.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../charts/trend_chart.dart';

/// One finished anxiety (GAD-7) or depression (PHQ-9) test.
class Screening {
  Screening.fromJson(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        type = json['type'] as String,
        score = (json['score'] as num).toInt(),
        max = (json['max'] as num).toInt(),
        severity = json['severity'] as String,
        takenAt = DateTime.parse(json['taken_at'] as String).toLocal();

  final int id, score, max;
  final String type, severity;
  final DateTime takenAt;

  (String, String, Color) get meaning => screeningMeaning(type, severity);
}

String screeningName(String type) => type == 'gad7' ? trx('Anxiety', 'ጭንቀት') : trx('Depression', 'ድብርት');

/// What a result says, in words, and its colour.
(String, String, Color) screeningMeaning(String type, String severity) => type == 'gad7'
    ? switch (severity) {
        'minimal' => (tr('Minimal Anxiety'), tr('Your symptoms reflect minimal nervous tension.'), FriendColors.success),
        'mild' => (tr('Mild Anxiety'), tr('Mild anxiety. Breathing exercises and thought records can help.'), FriendColors.primaryDeep),
        'moderate' => (tr('Moderate Anxiety'), tr('Moderate anxiety. Talking with a professional regularly is likely to help.'), FriendColors.warning),
        _ => (tr('Severe Anxiety'), tr('Severe anxiety. Please book a session with a licensed professional soon.'), FriendColors.error),
      }
    : switch (severity) {
        'minimal' => (tr('Minimal Depression'), tr('No significant depressive patterns indicated.'), FriendColors.success),
        'mild' => (tr('Mild Depression'), tr('Mild low mood. Daily physical movement and gratitude logging can help lift energy.'), FriendColors.primaryDeep),
        'moderate' => (tr('Moderate Depression'), tr('Moderate depression symptoms. Continued regular counseling sessions recommended.'), FriendColors.warning),
        'moderately_severe' => (tr('Moderately Severe'), tr('Moderately severe. Please book a session with a licensed professional.'), FriendColors.warning),
        _ => (tr('Severe Depression'), tr('Severe. Please speak with a licensed professional as soon as you can.'), FriendColors.error),
      };

/// Every test this person has taken, newest first.
final screeningsProvider = FutureProvider.autoDispose<List<Screening>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  await _moveOldResults(dio);
  final res = await dio.get<Map<String, dynamic>>('/screenings');
  return [for (final row in (res.data?['data'] as List? ?? const [])) Screening.fromJson((row as Map).cast<String, dynamic>())];
});

/// Older versions kept only the last result of each test, on the phone:
/// "12 · Moderate Anxiety · 2026-12-01". Bring it along, once.
Future<void> _moveOldResults(Dio dio) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    for (final type in const ['gad7', 'phq9']) {
      final key = 'akilil_screener_last_$type';
      final parts = prefs.getString(key)?.split(' · ');
      if (parts == null) continue;
      final score = int.tryParse(parts.first);
      final day = DateTime.tryParse(parts.last);
      if (score != null && day != null) {
        await dio.post('/screenings', data: {'type': type, 'score': score, 'taken_at': day.toUtc().toIso8601String()});
      }
      await prefs.remove(key);
    }
  } catch (_) {
    // Offline: it stays on the phone until next time.
  }
}

/// On top of the tests: the latest score of each, one tap from its history.
class ScreeningResultsCard extends ConsumerWidget {
  const ScreeningResultsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final results = ref.watch(screeningsProvider);
    if (results.hasError && !results.hasValue) {
      return CandyCard(
        child: Row(
          children: [
            Expanded(child: Text(trx("Couldn't load your results.", 'ውጤቶችዎን መጫን አልተቻለም።'))),
            TextButton(onPressed: () => ref.invalidate(screeningsProvider), child: Text(tr('Try again'))),
          ],
        ),
      );
    }
    final all = results.valueOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FriendSectionLabel(trx('My results', 'ውጤቶቼ')),
        FriendListGroup(
          children: [
            for (final type in const ['gad7', 'phq9'])
              Builder(builder: (context) {
                final last = all?.where((s) => s.type == type).firstOrNull;
                final count = all?.where((s) => s.type == type).length ?? 0;
                return InkWell(
                  onTap: last == null ? null : () => context.push('/assessments/$type'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        _ScoreDot(score: last?.score, color: last?.meaning.$3 ?? FriendColors.textMuted),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(screeningName(type), style: theme.textTheme.titleMedium),
                              Text(
                                all == null
                                    ? tr('Loading…')
                                    : last == null
                                        ? trx('Not taken yet', 'እስካሁን አልተወሰደም')
                                        : '${last.meaning.$1} · ${trDate('d MMM yyyy', last.takenAt)}',
                                style: theme.textTheme.bodySmall,
                              ),
                              if (count > 1)
                                Text(trx('See all $count results', 'ሁሉንም $count ውጤቶች ይመልከቱ'),
                                    style: theme.textTheme.labelMedium?.copyWith(color: FriendColors.primary)),
                            ],
                          ),
                        ),
                        if (last != null) const Icon(Icons.chevron_right_rounded, size: 22, color: FriendColors.textMuted),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ],
    );
  }
}

class _ScoreDot extends StatelessWidget {
  const _ScoreDot({required this.score, required this.color});
  final int? score;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
        child: Text(score?.toString() ?? '–', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color)),
      );
}

/// Every result of one test: the trend, then each score with its date.
class ScreeningHistoryScreen extends ConsumerWidget {
  const ScreeningHistoryScreen({super.key, required this.type});
  final String type;

  Future<void> _delete(BuildContext context, WidgetRef ref, Screening s) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(trx('Delete this result?', 'ይህ ውጤት ይሰረዝ?')),
        content: Text(trx('${trDate('d MMM yyyy', s.takenAt)}, score ${s.score}. This cannot be undone.',
            '${trDate('d MMM yyyy', s.takenAt)}፣ ውጤት ${s.score}። ይህ ሊመለስ አይችልም።')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Delete'))),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await ref.read(dioProvider).delete('/screenings/${s.id}');
      ref.invalidate(screeningsProvider);
    } on DioException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiErrorMessage(e.response?.data))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return FriendPageScaffold(
      eyebrow: trx('My results', 'ውጤቶቼ'),
      title: screeningName(type),
      subtitle: trx('Lower is better. Only you can see this.', 'ዝቅተኛ ቁጥር የተሻለ ነው። ይህን የሚያዩት እርስዎ ብቻ ነዎት።'),
      onRefresh: () async => ref.invalidate(screeningsProvider),
      body: ref.watch(screeningsProvider).when(
            loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: FriendLoader()),
            error: (_, _) => FriendEmptyState(
              icon: Icons.cloud_off_outlined,
              title: trx("Couldn't load your results", 'ውጤቶችዎን መጫን አልተቻለም'),
              ctaLabel: tr('Retry'),
              onCta: () => ref.invalidate(screeningsProvider),
            ),
            data: (all) {
              final mine = all.where((s) => s.type == type).toList();
              if (mine.isEmpty) {
                return FriendEmptyState(
                  icon: Icons.fact_check_outlined,
                  title: trx('No results yet', 'እስካሁን ውጤት የለም'),
                  ctaLabel: trx('Take the test', 'ፈተናውን ይውሰዱ'),
                  onCta: () => context.canPop() ? context.pop() : context.go('/assessments'),
                );
              }
              // One point a day: the last test of that day.
              final byDay = {for (final s in mine.reversed) DateUtils.dateOnly(s.takenAt): s};
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (byDay.length > 1) ...[
                    CandyCard(
                      padding: const EdgeInsets.fromLTRB(8, 18, 16, 10),
                      child: TrendChart(
                        points: [for (final e in byDay.entries) (day: e.key, value: e.value.score.toDouble())],
                        min: 0,
                        max: mine.first.max.toDouble(),
                        interval: mine.first.max / 3,
                        describe: (v) => trx('Score ${v.round()}', 'ውጤት ${v.round()}'),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  FriendListGroup(
                    children: [
                      for (final s in mine)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
                          child: Row(
                            children: [
                              _ScoreDot(score: s.score, color: s.meaning.$3),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(s.meaning.$1, style: theme.textTheme.titleMedium),
                                    Text(
                                      trx('${s.score} of ${s.max} · ${trDate('d MMM yyyy, h:mm a', s.takenAt)}',
                                          '${s.score} ከ${s.max} · ${trDate('d MMM yyyy, h:mm a', s.takenAt)}'),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: tr('Delete'),
                                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: FriendColors.textMuted),
                                onPressed: () => _delete(context, ref, s),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
    );
  }
}
