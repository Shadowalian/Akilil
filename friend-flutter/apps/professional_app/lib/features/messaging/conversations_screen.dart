import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/tr.dart';
import '../auth/auth_controller.dart';

final _conversationsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/conversations');
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

/// Opens (or creates) the private thread with a client.
Future<void> openConversationWith(BuildContext context, WidgetRef ref, int userId) async {
  try {
    final res = await ref.read(dioProvider).post<Map<String, dynamic>>('/conversations', data: {'participant_user_id': userId});
    final id = res.data?['id'] ?? (res.data?['data'] as Map?)?['id'];
    if (context.mounted && id != null) context.push('/messages/$id');
  } on DioException catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(apiErrorMessage(e.response?.data, tr("Couldn't open a conversation.")))),
    );
  }
}

/// Messages with clients. Threads are private between you and the client.
class ProConversationsScreen extends ConsumerWidget {
  const ProConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_conversationsProvider);
    final me = ref.watch(currentUserProvider)?.id;
    final theme = Theme.of(context);

    return FriendPageScaffold(
      eyebrow: tr('Messages'),
      title: tr('Messages'),
      subtitle: tr('Private threads with your clients.'),
      onRefresh: () async => ref.invalidate(_conversationsProvider),
      body: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        error: (_, _) => FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: tr("Couldn't load messages"),
          ctaLabel: tr('Try again'),
          onCta: () => ref.invalidate(_conversationsProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return FriendEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: tr('No conversations yet'),
              message: tr('Open a client from Clients and tap Message to start one.'),
            );
          }
          return FriendListGroup(
            dividerIndent: 64,
            children: [
              for (final c in list)
                Builder(builder: (context) {
                  final others = (c['participants'] as List? ?? const [])
                      .whereType<Map>()
                      .where((p) => p['id'] != me && p['user_id'] != me)
                      .map((p) => (p['name'] ?? '').toString())
                      .where((n) => n.isNotEmpty)
                      .toList();
                  final name = (c['title'] as String?)?.isNotEmpty == true ? c['title'] as String : (others.isEmpty ? tr('Client') : others.join(', '));
                  final last = c['last_message'] as Map?;
                  final preview = (last?['body'] ?? last?['content'] ?? '').toString();
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: FriendAvatar(initials: personInitial(name), size: 40),
                    title: Text(name, style: theme.textTheme.titleSmall),
                    subtitle: preview.isEmpty ? null : Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.chevron_right_rounded, color: FriendColors.textMuted),
                    onTap: () => context.push('/messages/${c['id']}'),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
