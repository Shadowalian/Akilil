import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

/// Notes already written for one session, oldest first.
final sessionNotesProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>((ref, id) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/appointments/$id/notes');
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>().reversed.toList();
});

/// Where the pro lands after ending a session, and to add to it later. Every
/// note is kept: a new one is added under the earlier ones.
class PostSessionNotesScreen extends ConsumerStatefulWidget {
  const PostSessionNotesScreen({super.key, required this.appointmentId});
  final String appointmentId;

  @override
  ConsumerState<PostSessionNotesScreen> createState() => _S();
}

class _S extends ConsumerState<PostSessionNotesScreen> {
  final _notes = TextEditingController();
  final _actions = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _notes.dispose();
    _actions.dispose();
    super.dispose();
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sessions');
    }
  }

  Future<void> _submit() async {
    final notes = _notes.text.trim();
    if (notes.isEmpty) {
      setState(() => _error = tr('Add a few notes before saving.'));
      return;
    }
    setState(() { _busy = true; _error = null; });
    final items = _actions.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    try {
      await ref.read(dioProvider).post(
        '/appointments/${widget.appointmentId}/notes',
        data: {
          'notes': notes,
          if (items.isNotEmpty) 'action_items': items,
        },
      );
      if (!mounted) return;
      friendCelebrate(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Session notes saved.'))),
      );
      _leave();
    } on DioException catch (e) {
      final data = e.response?.data;
      if (mounted) setState(() => _error = data is Map && data['message'] is String
          ? data['message'] as String
          : tr("Couldn't save your notes."));
    } catch (_) {
      if (mounted) setState(() => _error = tr("Couldn't save your notes."));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final earlier = ref.watch(sessionNotesProvider(widget.appointmentId)).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Session notes')),
        actions: [
          TextButton(onPressed: _busy ? null : _leave, child: Text(tr('Skip'))),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          BuddySays(
            title: earlier.isEmpty ? tr('How did it go?') : trx('Add to your notes', 'ወደ ማስታወሻዎ ይጨምሩ'),
            text: tr('Private to you — clients never see these notes.'),
            mood: BuddyMood.cheer,
          ),
          const SizedBox(height: 18),
          for (final n in earlier) ...[SessionNoteCard(note: n), const SizedBox(height: 12)],
          CandyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _notes,
                  minLines: 5,
                  maxLines: 12,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: earlier.isEmpty ? tr('Notes') : trx('New note', 'አዲስ ማስታወሻ'),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _actions,
                  decoration: InputDecoration(
                    labelText: tr('Action items (optional)'),
                    hintText: tr('Breathing exercise, journal daily'),
                    helperText: tr('Separate each item with a comma.'),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 20),
          FriendGlowButton(label: tr('Save notes'), icon: Icons.check_rounded, busy: _busy, expanded: true, onPressed: _submit),
        ],
      ),
    );
  }
}

/// One saved note: when it was written, the note and its action items.
class SessionNoteCard extends StatelessWidget {
  const SessionNoteCard({super.key, required this.note});
  final Map<String, dynamic> note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final at = DateTime.tryParse('${note['created_at']}');
    final items = (note['action_items'] as List? ?? const []).join(', ');
    return CandyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (at != null) Text(trDate('EEE d MMM, h:mm a', at), style: theme.labelMedium?.copyWith(color: FriendColors.textMuted)),
          const SizedBox(height: 4),
          Text('${note['notes'] ?? ''}'.trim(), style: theme.bodyMedium),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('${tr('Plan')}: $items', style: theme.bodySmall),
          ],
        ],
      ),
    );
  }
}
