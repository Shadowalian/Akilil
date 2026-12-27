import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/tr.dart';
import '../auth/auth_controller.dart';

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
    final async = ref.watch(messageInboxProvider);
    final me = ref.watch(currentUserProvider)?.id;
    final theme = Theme.of(context);

    return FriendPageScaffold(
      eyebrow: tr('Messages'),
      title: tr('Messages'),
      subtitle: tr('Private threads with your clients.'),
      onRefresh: () => ref.read(messageInboxProvider.notifier).load(),
      body: async.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(32),
          child: FriendLoader(),
        ),
        error: (_, _) => FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: tr("Couldn't load messages"),
          ctaLabel: tr('Try again'),
          onCta: () => ref.read(messageInboxProvider.notifier).load(),
        ),
        data: (list) {
          if (list.isEmpty) {
            return FriendEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: tr('No conversations yet'),
              message: tr('Open a client from Clients and tap Message to start one.'),
            );
          }
          return Column(
            children: [
              for (final (i, c) in list.indexed)
                Builder(builder: (context) {
                  final name = conversationName(c, me, fallback: tr('Client'));
                  final last = c['last_message'] as Map?;
                  final preview = (last?['preview'] ?? '').toString();
                  final unread = (c['unread_count'] as num?)?.toInt() ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FriendPopIn(
                      index: i,
                      child: FriendChunky(
                        onTap: () => context.push('/messages/${c['id']}'),
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            FriendAvatar(initials: personInitial(name), size: 50),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  if (preview.isNotEmpty)
                                    Text(
                                      preview,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: unread > 0 ? FriendColors.textPrimary : FriendColors.textSecondary,
                                        fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            CountOrArrow(unread),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}
