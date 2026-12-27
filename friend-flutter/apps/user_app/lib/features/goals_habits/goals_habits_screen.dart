import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_user/l10n/tr.dart';

typedef _Item = Map<String, dynamic>;

final _goalsProvider = FutureProvider.autoDispose<List<_Item>>((ref) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/goals');
  return ((res.data?['data'] as List?) ?? const []).cast<_Item>();
});

final _habitsProvider = FutureProvider.autoDispose<List<_Item>>((ref) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/habits');
  return ((res.data?['data'] as List?) ?? const []).cast<_Item>();
});

int _progressOf(_Item goal) => ((goal['progress'] as num?)?.toInt() ?? 0).clamp(0, 100);

/// Goals and habits on one page: big things you move towards, step by step,
/// and small things you tick off every day.
class GoalsHabitsScreen extends ConsumerWidget {
  const GoalsHabitsScreen({super.key});

  /// Saves a change and reloads the list. Says so when it does not work.
  static Future<bool> _save(BuildContext context, WidgetRef ref, Future<void> Function(Dio dio) change) async {
    try {
      await change(ref.read(dioProvider));
      ref.invalidate(_goalsProvider);
      ref.invalidate(_habitsProvider);
      // Wait for the new list: on a slow line the old "0%" would stay on
      // screen and look as if nothing had been saved.
      await Future.wait([ref.read(_goalsProvider.future), ref.read(_habitsProvider.future)])
          .timeout(const Duration(seconds: 8))
          .then<void>((_) {}, onError: (_) {});
      return true;
    } on DioException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(apiErrorMessage(e.response?.data, trx("Couldn't save. Try again.", 'ማስቀመጥ አልተቻለም። እንደገና ይሞክሩ።'))),
        ));
      }
      return false;
    }
  }

  static Future<String?> _askTitle(BuildContext context, {required String heading, required String hint, String initial = ''}) =>
      showDialog<String>(
        context: context,
        builder: (_) => _TitleDialog(heading: heading, hint: hint, initial: initial),
      );

  static Future<bool> _confirmDelete(BuildContext context, String title) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(trx('Delete "$title"?', '"$title" ይሰረዝ?')),
          content: Text(trx('This cannot be undone.', 'ይህ ሊመለስ አይችልም።')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('Delete'))),
          ],
        ),
      ) ==
      true;

  Future<void> _addGoal(BuildContext context, WidgetRef ref) async {
    final title = await _askTitle(context,
        heading: trx('New goal', 'አዲስ ግብ'), hint: trx('For example: Sleep before 11', 'ለምሳሌ፦ ከ5 ሰዓት በፊት መተኛት'));
    if (title == null || !context.mounted) return;
    await _save(context, ref, (dio) => dio.post('/goals', data: {'title': title}));
  }

  Future<void> _addHabit(BuildContext context, WidgetRef ref) async {
    final title = await _askTitle(context,
        heading: trx('New habit', 'አዲስ ልማድ'), hint: trx('For example: Walk for 20 minutes', 'ለምሳሌ፦ 20 ደቂቃ በእግር መሄድ'));
    if (title == null || !context.mounted) return;
    await _save(context, ref, (dio) => dio.post('/habits', data: {'title': title}));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FriendPageScaffold(
      eyebrow: tr('Growth'),
      title: tr('What you\'re building'),
      subtitle: tr('Big things you\'re heading towards, small things you repeat.'),
      onRefresh: () async {
        ref.invalidate(_goalsProvider);
        ref.invalidate(_habitsProvider);
      },
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Section(
            title: tr('Goals'),
            hint: trx('Tap a goal to move it forward.', 'ግቡን ወደፊት ለማራመድ ይንኩት።'),
            icon: Icons.flag_outlined,
            emptyTitle: trx('No goals yet', 'እስካሁን ግብ የለም'),
            emptyMessage: tr('Name one thing you\'re moving towards.'),
            errorText: trx("Couldn't load your goals.", 'ግቦችዎን መጫን አልተቻለም።'),
            async: ref.watch(_goalsProvider),
            onRetry: () => ref.invalidate(_goalsProvider),
            onAdd: () => _addGoal(context, ref),
            itemBuilder: (goal) => _GoalCard(goal: goal),
          ),
          const SizedBox(height: 24),
          _Section(
            title: tr('Habits'),
            hint: trx('Tick it off each day you do it.', 'ባደረጉት ቀን ሁሉ ምልክት ያድርጉ።'),
            icon: Icons.repeat,
            emptyTitle: trx('No habits yet', 'እስካሁን ልማድ የለም'),
            emptyMessage: tr('Small things, repeated, add up.'),
            errorText: trx("Couldn't load your habits.", 'ልማዶችዎን መጫን አልተቻለም።'),
            async: ref.watch(_habitsProvider),
            onRetry: () => ref.invalidate(_habitsProvider),
            onAdd: () => _addHabit(context, ref),
            itemBuilder: (habit) => _HabitCard(habit: habit),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.hint,
    required this.icon,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.errorText,
    required this.async,
    required this.onRetry,
    required this.onAdd,
    required this.itemBuilder,
  });

  final String title, hint, emptyTitle, emptyMessage, errorText;
  final IconData icon;
  final AsyncValue<List<_Item>> async;
  final VoidCallback onRetry, onAdd;
  final Widget Function(_Item) itemBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: theme.textTheme.headlineSmall)),
            TextButton.icon(onPressed: onAdd, icon: const Icon(Icons.add_rounded, size: 18), label: Text(tr('Add'))),
          ],
        ),
        const SizedBox(height: 4),
        async.when(
          skipLoadingOnReload: true,
          loading: () => const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: FriendLoader()),
          error: (_, _) => CandyCard(
            child: Row(
              children: [
                Expanded(child: Text(errorText, style: theme.textTheme.bodyMedium)),
                TextButton(onPressed: onRetry, child: Text(tr('Try again'))),
              ],
            ),
          ),
          data: (items) => items.isEmpty
              ? CandyCard(
                  padding: EdgeInsets.zero,
                  child: FriendEmptyState(icon: icon, title: emptyTitle, message: emptyMessage, ctaLabel: tr('Add'), onCta: onAdd),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(hint, style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary)),
                    ),
                    for (final item in items) ...[
                      KeyedSubtree(key: ValueKey(item['id']), child: itemBuilder(item)),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});
  final _Item goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final done = goal['status'] == 'completed';
    final progress = done ? 100 : _progressOf(goal);
    return CandyCard(
      onTap: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (_) => _GoalSheet(goal: goal),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(done ? Icons.check_circle_rounded : Icons.flag_outlined, color: done ? FriendColors.success : FriendColors.primary),
              const SizedBox(width: 12),
              Expanded(child: Text(goal['title'] as String? ?? tr('Untitled'), style: theme.textTheme.titleMedium)),
              const SizedBox(width: 8),
              Text(done ? trx('Done', 'ተጠናቋል') : '$progress%',
                  style: theme.textTheme.labelLarge?.copyWith(color: done ? FriendColors.success : FriendColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 12),
          FriendProgressBar(value: progress / 100, height: 12, color: done ? FriendColors.success : FriendColors.primary),
        ],
      ),
    );
  }
}

/// Move a goal along, finish it, rename it or let it go.
class _GoalSheet extends ConsumerStatefulWidget {
  const _GoalSheet({required this.goal});
  final _Item goal;

  @override
  ConsumerState<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends ConsumerState<_GoalSheet> {
  late int _progress = widget.goal['status'] == 'completed' ? 100 : _progressOf(widget.goal);
  late String _title = widget.goal['title'] as String? ?? '';
  bool _busy = false;

  String get _path => '/goals/${widget.goal['id']}';

  Future<void> _put(Map<String, dynamic> data, {bool close = true}) async {
    setState(() => _busy = true);
    final ok = await GoalsHabitsScreen._save(context, ref, (dio) => dio.put(_path, data: data));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && close) Navigator.pop(context);
  }

  Future<void> _saveProgress() async {
    final finished = _progress == 100;
    if (finished && widget.goal['status'] != 'completed') friendCelebrate(context);
    await _put({'progress': _progress, 'status': finished ? 'completed' : 'active'});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(_title, style: theme.textTheme.headlineMedium)),
                IconButton(
                  tooltip: trx('Rename', 'ስም ቀይር'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: _busy
                      ? null
                      : () async {
                          final title = await GoalsHabitsScreen._askTitle(context,
                              heading: trx('Rename goal', 'የግቡን ስም ቀይር'), hint: '', initial: _title);
                          if (title == null || !mounted) return;
                          setState(() => _title = title);
                          await _put({'title': title}, close: false);
                        },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(trx('How far along are you?', 'ምን ያህል ደርሰዋል?'), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text('$_progress%', textAlign: TextAlign.center, style: theme.textTheme.displaySmall?.copyWith(color: FriendColors.primary)),
            Slider(
              value: _progress.toDouble(),
              max: 100,
              divisions: 20,
              label: '$_progress%',
              onChanged: (v) => setState(() => _progress = v.round()),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                for (final step in const [10, 25])
                  ActionChip(label: Text('+$step%'), onPressed: () => setState(() => _progress = (_progress + step).clamp(0, 100))),
                ActionChip(
                  avatar: const Icon(Icons.check_rounded, size: 18),
                  label: Text(trx('I did it', 'አሳክቻለሁ')),
                  onPressed: () => setState(() => _progress = 100),
                ),
              ],
            ),
            const SizedBox(height: 20),
            FriendGlowButton(label: trx('Save', 'አስቀምጥ'), expanded: true, onPressed: _busy ? null : _saveProgress),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      if (!await GoalsHabitsScreen._confirmDelete(context, _title) || !context.mounted) return;
                      final ok = await GoalsHabitsScreen._save(context, ref, (dio) => dio.delete(_path));
                      if (ok && context.mounted) Navigator.pop(context);
                    },
              child: Text(trx('Delete goal', 'ግቡን ሰርዝ'), style: const TextStyle(color: FriendColors.error)),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitCard extends ConsumerStatefulWidget {
  const _HabitCard({required this.habit});
  final _Item habit;

  @override
  ConsumerState<_HabitCard> createState() => _HabitCardState();
}

class _HabitCardState extends ConsumerState<_HabitCard> {
  /// What was just tapped, shown while it is being saved.
  bool? _tapped;

  Future<void> _toggle(bool done) async {
    setState(() => _tapped = done);
    final ok = await GoalsHabitsScreen._save(
      context,
      ref,
      (dio) => dio.post('/habits/${widget.habit['id']}/log', data: {
        'log_date': DateTime.now().toIso8601String().substring(0, 10),
        'completed': done,
      }),
    );
    if (ok) await ref.read(_habitsProvider.future).then((_) {}, onError: (_) {});
    if (mounted) setState(() => _tapped = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = widget.habit;
    final title = h['title'] as String? ?? tr('Untitled');
    final done = _tapped ?? h['done_today'] == true;
    final streak = (h['streak'] as num?)?.toInt() ?? 0;
    return CandyCard(
      onTap: _tapped != null ? null : () => _toggle(!done),
      padding: const EdgeInsets.fromLTRB(6, 8, 4, 8),
      child: Row(
        children: [
          Checkbox(
            value: done,
            shape: const CircleBorder(),
            activeColor: FriendColors.success,
            onChanged: _tapped != null ? null : (v) => _toggle(v == true),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(
                  [
                    done ? trx('Done today', 'ዛሬ ተደርጓል') : trx('Not done yet today', 'ዛሬ ገና አልተደረገም'),
                    if (streak > 1) trx('$streak days in a row', 'ተከታታይ $streak ቀናት'),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: trx('More', 'ተጨማሪ'),
            onSelected: (v) async {
              if (v == 'rename') {
                final name = await GoalsHabitsScreen._askTitle(context,
                    heading: trx('Rename habit', 'የልማዱን ስም ቀይር'), hint: '', initial: title);
                if (name == null || !context.mounted) return;
                await GoalsHabitsScreen._save(context, ref, (dio) => dio.put('/habits/${h['id']}', data: {'title': name}));
              } else if (await GoalsHabitsScreen._confirmDelete(context, title) && context.mounted) {
                await GoalsHabitsScreen._save(context, ref, (dio) => dio.delete('/habits/${h['id']}'));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'rename', child: Text(trx('Rename', 'ስም ቀይር'))),
              PopupMenuItem(value: 'delete', child: Text(tr('Delete'))),
            ],
          ),
        ],
      ),
    );
  }
}

class _TitleDialog extends StatefulWidget {
  const _TitleDialog({required this.heading, required this.hint, required this.initial});
  final String heading, hint, initial;

  @override
  State<_TitleDialog> createState() => _TitleDialogState();
}

class _TitleDialogState extends State<_TitleDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.heading),
        content: TextField(
          controller: _text,
          autofocus: true,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: widget.hint, counterText: ''),
          onChanged: (_) => setState(() {}),
          onSubmitted: (v) => v.trim().isEmpty ? null : Navigator.pop(context, v.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
          FilledButton(
            onPressed: _text.text.trim().isEmpty ? null : () => Navigator.pop(context, _text.text.trim()),
            child: Text(trx('Save', 'አስቀምጥ')),
          ),
        ],
      );
}
