import 'package:friend_user/l10n/tr.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';


import 'package:core/core.dart';

final _ventsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/vents');
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

/// Vents — a private pressure valve. The backend only ever returns the user's
/// own vents, so this list is nobody else's business, which is exactly why the
/// composer sits right at the top with no ceremony around it.
class VentsScreen extends ConsumerStatefulWidget {
  const VentsScreen({super.key});

  @override
  ConsumerState<VentsScreen> createState() => _VentsScreenState();
}

class _VentsScreenState extends ConsumerState<VentsScreen> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final content = _controller.text.trim();
    if (content.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(dioProvider).post('/vents', data: {
        'content_type': 'text',
        'content': content,
        'is_anonymous': false,
      });
      _controller.clear();
      ref.invalidate(_ventsProvider);
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? apiErrorMessage(e.response!.data)
          : trx("Couldn't save that.", 'ማስቀመጥ አልተቻለም።');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_ventsProvider);

    return FriendPageScaffold(
      eyebrow: tr('Release'),
      title: tr('Let it out'),
      subtitle: tr('Only you can see this. No replies, no fixing.'),
      onRefresh: () async => ref.invalidate(_ventsProvider),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CandyCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TextField(
                  controller: _controller,
                  minLines: 3,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: trx("What's sitting on your chest?", 'ልብዎ ላይ ምን ከብዶዎታል?'),
                    border: InputBorder.none,
                  ),
                ),
                const SizedBox(height: 8),
                FriendGlowButton(
                  label: tr('Release'),
                  icon: Icons.send,
                  onPressed: _sending ? null : _send,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          async.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: FriendLoader(),
            ),
            error: (_, __) => FriendEmptyState(
              icon: Icons.cloud_off_outlined,
              title: trx("Couldn't load your vents", 'የጻፏቸውን መጫን አልተቻለም'),
              message: tr('Check your connection and try again.'),
              ctaLabel: tr('Try again'),
              onCta: () => ref.invalidate(_ventsProvider),
            ),
            data: (vents) {
              if (vents.isEmpty) {
                return FriendEmptyState(
                  icon: Icons.air,
                  title: tr('Nothing here yet'),
                  message: tr('Whatever you write stays between you and you.'),
                );
              }
              return Column(
                children: [
                  for (final v in vents) ...[
                    _VentCard(vent: v),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _VentCard extends ConsumerWidget {
  const _VentCard({required this.vent});

  final Map<String, dynamic> vent;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete this?')),
        content: Text(tr('It is gone for good, for you too.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('Cancel'))),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(tr('Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(dioProvider).delete('/vents/${vent['id']}');
    } on DioException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(trx("Couldn't delete it. Try again.", 'መሰረዝ አልተቻለም። እንደገና ይሞክሩ።'))),
      );
      return;
    }
    if (context.mounted) ref.invalidate(_ventsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final created = DateTime.tryParse(vent['created_at'] as String? ?? '');
    final isVoice = vent['content_type'] == 'voice';

    return CandyCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (created != null)
                Expanded(child: Text(trDate('MMM d • h:mm a', created.toLocal()), style: theme.textTheme.bodySmall))
              else
                const Spacer(),
              IconButton(
                tooltip: tr('Delete'),
                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: FriendColors.textMuted),
                onPressed: () => _delete(context, ref),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              isVoice
                  ? trx('Voice vent · ${vent['voice_duration_seconds'] ?? '—'}s', 'የድምፅ መተንፈሻ · ${vent['voice_duration_seconds'] ?? '—'} ሰከንድ')
                  : (vent['content'] as String? ?? ''),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
