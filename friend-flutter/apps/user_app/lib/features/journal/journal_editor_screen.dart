import 'package:friend_user/l10n/tr.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../brand/freud_art.dart';

/// Journal editor — create or edit an entry. Sends the body markdown
/// to the server. The 1–7 mood picker is part of the spec — feeds
/// into the analytics chart on the next screen.
class JournalEditorScreen extends ConsumerStatefulWidget {
  const JournalEditorScreen({super.key, this.entryId});
  final String? entryId;

  @override
  ConsumerState<JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends ConsumerState<JournalEditorScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  int? _mood;
  bool _busy = false;
  bool _loading = false;
  bool _failed = false;

  /// What is already on the server, to know whether leaving loses anything.
  String _saved = '|';

  bool get _changed => '${_title.text.trim()}|${_body.text.trim()}' != _saved;

  @override
  void initState() {
    super.initState();
    if (widget.entryId != null) _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get<Map<String, dynamic>>('/journal-entries/${widget.entryId}');
      final data = res.data?['data'] as Map<String, dynamic>? ?? res.data ?? const {};
      if (!mounted) return;
      setState(() {
        _title.text = data['title'] as String? ?? '';
        _body.text = data['content'] as String? ?? '';
        _mood = (data['mood_score'] as num?)?.toInt();
        _saved = '${_title.text.trim()}|${_body.text.trim()}';
      });
    } catch (_) {
      // Never an empty editor over a saved entry: saving would wipe it.
      _failed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_body.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Write something first.'))),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final dio = ref.read(dioProvider);
      final payload = {
        'title': _title.text.trim().isEmpty ? null : _title.text.trim(),
        'content': _body.text,
        'mood_score': _mood,
      };
      if (widget.entryId == null) {
        await dio.post('/journal-entries', data: payload);
      } else {
        await dio.put('/journal-entries/${widget.entryId}', data: payload);
      }
      if (!mounted) return;
      _leave();
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiErrorMessage(e.response?.data, tr('Save failed.')))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _leave() {
    _saved = '${_title.text.trim()}|${_body.text.trim()}';
    context.canPop() ? context.pop(true) : context.go('/journal');
  }

  /// Leaving with unsaved writing asks first.
  Future<void> _back() async {
    if (_changed) {
      final drop = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(trx('Leave without saving?', 'ሳያስቀምጡ ይውጡ?')),
          content: Text(trx('What you wrote will be lost.', 'የጻፉት ይጠፋል።')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(trx('Leave', 'ውጣ'))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(trx('Keep writing', 'መጻፌን ልቀጥል'))),
          ],
        ),
      );
      if (drop != true || !mounted) return;
    }
    _leave();
  }

  Future<void> _delete() async {
    if (widget.entryId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Delete this entry?')),
        content: Text(tr('This can\'t be undone.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(tr('Keep'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FriendColors.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr('Delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(dioProvider).delete('/journal-entries/${widget.entryId}');
      if (mounted) _leave();
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e.response?.data, trx("Couldn't delete it. Try again.", 'መሰረዝ አልተቻለም። እንደገና ይሞክሩ።')))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const FriendTabScaffold(
        body: FriendLoader(),
      );
    }

    if (_failed) {
      return FriendTabScaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(padding: EdgeInsets.fromLTRB(8, 8, 0, 0), child: FriendBackButton()),
            Expanded(
              child: FriendEmptyState(
                icon: Icons.cloud_off_outlined,
                title: trx("Couldn't open this entry", 'ይህን ጽሑፍ መክፈት አልተቻለም'),
                message: tr('Check your connection and try again.'),
                ctaLabel: tr('Try again'),
                onCta: _load,
              ),
            ),
          ],
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: _editor(context),
    );
  }

  Widget _editor(BuildContext context) {
    return FriendTabScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 24, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                icon: const Icon(Icons.arrow_back_rounded, size: 24),
                onPressed: _back,
              ),
            ),
          ),
          FriendPageHeader(
            eyebrow: tr('Journal'),
            title: widget.entryId == null ? tr('New entry') : tr('Edit entry'),
            subtitle: tr('Your entries are encrypted at rest.'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.entryId != null) ...[
                  FriendIconChip(
                    icon: Icons.delete_outline,
                    tooltip: tr('Delete'),
                    onPressed: _delete,
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 18)),
                  onPressed: _busy ? null : _save,
                  child: Text(_busy ? tr('Saving…') : tr('Save')),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                children: [
                  TextField(
                    controller: _title,
                    decoration: InputDecoration(
                      labelText: tr('Title (optional)'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: TextField(
                      controller: _body,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      decoration: InputDecoration(
                        labelText: tr('What\'s on your mind?'),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _MoodPicker(
                    value: _mood,
                    onChanged: (v) => setState(() => _mood = v),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MoodPicker extends StatelessWidget {
  const _MoodPicker({required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(tr('Mood'), style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(width: 12),
        for (var i = 1; i <= 7; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: value == i,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(value == i ? null : i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: value == null || value == i ? 1 : 0.45,
                    child: FreudArt.moodFaceAt(valence: (i - 1) / 6, size: 34, selected: value == i),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
