import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_user/l10n/tr.dart';
import 'package:go_router/go_router.dart';

/// Asks a professional who is open for walk-ins for a free talk right now.
Future<void> askToTalkNow(BuildContext context, {required int userId, required String name}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _WalkInSheet(userId: userId, name: name),
  );
  if (sent != true || !context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(trx('Asked. We will tell you when $name answers.', 'ጥያቄዎ ተልኳል። $name ሲመልሱ እናሳውቅዎታለን።')),
  ));
  context.go('/appointments');
}

class _WalkInSheet extends ConsumerStatefulWidget {
  const _WalkInSheet({required this.userId, required this.name});
  final int userId;
  final String name;

  @override
  ConsumerState<_WalkInSheet> createState() => _WalkInSheetState();
}

class _WalkInSheetState extends ConsumerState<_WalkInSheet> {
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).post('/appointments/listening-request', data: {
        'professional_user_id': widget.userId,
        if (_note.text.trim().isNotEmpty) 'message': _note.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = apiErrorMessage(e.response?.data, trx("Couldn't send it. Try again.", 'መላክ አልተቻለም። እንደገና ይሞክሩ።'));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 4, 24, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(trx('Talk now, free', 'አሁን በነጻ ይነጋገሩ'), style: theme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              trx('We ask ${widget.name} right away. If they accept, the call opens under Sessions. If nobody answers within an hour, the request ends.',
                  'አሁኑኑ ${widget.name}ን እንጠይቃለን። ከተቀበሉ ጥሪው በ"ቆይታዎች" ስር ይከፈታል። በአንድ ሰዓት ውስጥ መልስ ካልተገኘ ጥያቄው ያበቃል።'),
              style: theme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: trx('What is on your mind? (optional)', 'ምን እያሰቡ ነው? (አማራጭ)'),
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: theme.bodySmall?.copyWith(color: FriendColors.error)),
              ),
            const SizedBox(height: 8),
            FriendGlowButton(label: trx('Ask now', 'አሁን ጠይቅ'), expanded: true, onPressed: _busy ? null : _send),
          ],
        ),
      ),
    );
  }
}
