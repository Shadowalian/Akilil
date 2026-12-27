import 'package:friend_user/l10n/tr.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../../l10n/app_locale.dart';
import '../brand/freud_art.dart';
import '../charts/trend_chart.dart';
import '../core_data/seed_data.dart';
import 'mood_analytics_screen.dart';

final _journalProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/journal-entries');
  return ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
});

/// Open the editor, then reload the list so a new or edited entry (and its
/// title) shows straight away.
Future<void> _openEditor(BuildContext context, WidgetRef ref, String path) async {
  await context.push(path);
  ref.invalidate(_journalProvider);
  ref.invalidate(_moodWeekProvider);
}

final _moodWeekProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>(
    '/mood-logs/analytics',
    queryParameters: {'group_by': 'day', 'days': 14},
  );
  return res.data ?? const {};
});

class JournalListScreen extends ConsumerWidget {
  const JournalListScreen({super.key});


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_journalProvider);
    final moodWeek = ref.watch(_moodWeekProvider);
    final s = ref.watch(stringsProvider);

    final promptIndex =
        DateTime.now().day % SeedData.journalPrompts.length;
    final tonightPrompt =
        tr(SeedData.journalPrompts[promptIndex]['prompt'] ?? s.journalDefaultPrompt);

    return FriendTabScaffold(
      onRefresh: () async {
        ref.invalidate(_journalProvider);
        ref.invalidate(_moodWeekProvider);
      },
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          FriendLayout.horizontal,
          12,
          FriendLayout.horizontal,
          FriendLayout.horizontal + 24,
        ),
        children: [
          _JournalHeader(
            title: s.journalScreenTitle,
            onNew: () => _openEditor(context, ref, '/journal/edit'),
            onInsights: () => context.push('/mood/analytics'),
          ),
          const SizedBox(height: 20),
          moodWeek.when(
            loading: () => const SizedBox.shrink(),
            error: (error, stackTrace) => Row(
              children: [
                Expanded(
                  child: Text(
                    trx("Couldn't load your mood trend.", 'የስሜት አዝማሚያዎን መጫን አልተቻለም።'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton(onPressed: () => ref.invalidate(_moodWeekProvider), child: Text(tr('Try again'))),
              ],
            ),
            data: (data) => _ThisWeekMoodCard(
              data: data,
              strings: s,
            ),
          ),
          const SizedBox(height: 12),
          _PromptCard(
            label: s.tonightsPrompt,
            prompt: tonightPrompt,
            onTap: () => _openEditor(context, ref, '/journal/edit'),
          ),
          const SizedBox(height: 22),
          const SizedBox(height: 8),
          FriendSectionLabel(s.recent),
          async.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (e, _) => FriendEmptyState(
              icon: Icons.cloud_off_outlined,
              title: s.journalLoadError,
              message: s.cantReach,
              ctaLabel: s.retry,
              onCta: () => ref.invalidate(_journalProvider),
            ),
            data: (list) {
              if (list.isEmpty) {
                return CandyCard(
                  child: FriendEmptyState(
                    icon: Icons.edit_note_outlined,
                    title: s.journalEmptyTitle,
                    message: s.journalEmptyMessage,
                    ctaLabel: s.newJournalEntry,
                    onCta: () => _openEditor(context, ref, '/journal/edit'),
                  ),
                );
              }
              return Column(
                children: [
                  for (final e in list) ...[
                    _JournalEntryTile(
                      entry: e,
                      sharedLabel: _sharedLabel(e, s),
                      onTap: () => _openEditor(context, ref, '/journal/${e['id']}'),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String? _sharedLabel(Map<String, dynamic> e, S s) {
    final name = e['shared_with_name'] as String? ??
        e['therapist_name'] as String? ??
        e['shared_with'] as String?;
    if (name != null && name.isNotEmpty) return s.sharedWith(name);
    if (e['shared_with_therapist'] == true) return s.sharedWithCareTeam;
    return null;
  }
}

class _JournalHeader extends StatelessWidget {
  const _JournalHeader({
    required this.title,
    required this.onNew,
    required this.onInsights,
  });

  final String title;
  final VoidCallback onNew;
  final VoidCallback onInsights;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Opened from Profile (not the tab bar): offer the way back.
        if (Navigator.of(context).canPop()) ...[
          Transform.translate(offset: const Offset(-12, 0), child: const FriendBackButton()),
        ],
        Expanded(child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineLarge))),
        FriendIconChip(
          icon: Icons.insights_outlined,
          tooltip: tr('Mood'),
          onPressed: onInsights,
        ),
        const SizedBox(width: 8),
        FriendIconChip(icon: Icons.add_rounded, tooltip: tr('New entry'), filled: true, onPressed: onNew),
      ],
    );
  }
}

class _ThisWeekMoodCard extends StatelessWidget {
  const _ThisWeekMoodCard({
    required this.data,
    required this.strings,
  });

  final Map<String, dynamic> data;
  final S strings;

  @override
  Widget build(BuildContext context) {
    // By date, not by position: this week is the last seven days, however
    // many of them have a mood.
    final today = DateUtils.dateOnly(DateTime.now());
    final points = moodPoints(data);
    int age(TrendPoint p) => today.difference(DateUtils.dateOnly(p.day)).inHours ~/ 24;
    final week = points.where((p) => age(p) < 7).toList();
    final prior = points.where((p) => age(p) >= 7 && age(p) < 14).toList();
    double? mean(List<TrendPoint> days) =>
        days.isEmpty ? null : days.fold(0.0, (sum, p) => sum + p.value) / days.length;
    final weekMean = mean(week);
    final priorMean = mean(prior);
    if (weekMean == null) {
      return CandyCard(
        onTap: () => context.push('/mood'),
        child: Row(
          children: [
            const Icon(Icons.mood_rounded, color: FriendColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(trx('No mood logged this week. Tap to add one.', 'በዚህ ሳምንት ስሜት አልተመዘገበም። ለመጨመር ይንኩ።'),
                  style: Theme.of(context).textTheme.bodyMedium),
            ),
            const Icon(Icons.chevron_right_rounded, color: FriendColors.textMuted),
          ],
        ),
      );
    }

    var summary = strings.journalMoodSummary;
    if (weekMean < 2.5) {
      summary = strings.journalMoodTough;
    } else if (weekMean < 4) {
      summary = strings.journalMoodMixed;
    } else if (weekMean < 5.5) {
      summary = strings.journalMoodSteady;
    }

    final change = priorMean == null ? null : weekMean - priorMean;
    final trend = switch (change) {
      null => null,
      > 0.3 => trx('Better than last week', 'ካለፈው ሳምንት የተሻለ'),
      < -0.3 => trx('Harder than last week', 'ካለፈው ሳምንት የከበደ'),
      _ => trx('About the same as last week', 'እንደ ባለፈው ሳምንት ገደማ'),
    };
    final spots = [for (final p in week) FlSpot(6.0 - age(p), p.value)];

    return CandyCard(
      onTap: () => context.push('/mood/analytics'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(strings.thisWeek, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: FriendColors.textMuted)),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(summary, style: Theme.of(context).textTheme.titleMedium),
                    if (trend != null) ...[
                      const SizedBox(height: 4),
                      Text(trend, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              if (spots.length >= 2)
                SizedBox(
                  width: 96,
                  height: 40,
                  child: LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: 6,
                      minY: 1,
                      maxY: 7,
                      gridData: const FlGridData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      borderData: FlBorderData(show: false),
                      lineTouchData: const LineTouchData(enabled: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          barWidth: 2,
                          color: FriendColors.primary,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            color: FriendColors.primaryLight
                                .withValues(alpha: 0.55),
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
    );
  }
}

class _PromptCard extends StatelessWidget {
  const _PromptCard({
    required this.label,
    required this.prompt,
    required this.onTap,
  });

  final String label;
  final String prompt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CandyCard(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: FriendColors.textMuted)),
                const SizedBox(height: 6),
                Text(prompt, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.edit_outlined, size: 20, color: FriendColors.textMuted),
        ],
      ),
    );
  }
}

class _JournalEntryTile extends StatelessWidget {
  const _JournalEntryTile({
    required this.entry,
    required this.onTap,
    this.sharedLabel,
  });

  final Map<String, dynamic> entry;
  final VoidCallback onTap;
  final String? sharedLabel;

  @override
  Widget build(BuildContext context) {
    final created =
        DateTime.tryParse(entry['created_at'] as String? ?? '');
  final badge =
        created != null ? trDate('MMM', created.toLocal()) : '';
    final preview = (entry['content'] as String? ?? '')
        .split('\n')
        .first
        .trim();

    final theme = Theme.of(context);
    return CandyCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(color: FriendColors.recessed, borderRadius: BorderRadius.circular(FriendRadii.medium)),
            child: Column(
              children: [
                Text(created != null ? '${created.toLocal().day}' : '—', style: theme.textTheme.titleMedium?.copyWith(fontFeatures: friendTabular)),
                Text(badge, style: theme.textTheme.labelSmall),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        (entry['title'] as String?)?.trim().isNotEmpty == true ? entry['title'] as String : tr('Untitled'),
                        style: theme.textTheme.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (entry['mood_score'] is num)
                      FreudArt.moodFaceAt(valence: (((entry['mood_score'] as num).toInt().clamp(1, 7)) - 1) / 6, size: 22),
                  ],
                ),
                if (preview.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
                ],
                if (sharedLabel != null) ...[
                  const SizedBox(height: 6),
                  Text(sharedLabel!, style: theme.textTheme.labelMedium?.copyWith(color: FriendColors.primary)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
