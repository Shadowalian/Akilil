import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:core/core.dart';

import 'client_detail_screen.dart';

/// Clients list — guests the pro has hosted at least once. Pulls
/// from /me/professional-profile's sessions and groups by guest user.
/// v1: flat list with last-session date and total session count.
final _clientsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/professional/clients');
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

class ClientsScreen extends ConsumerWidget {
  const ClientsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_clientsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Clients'))),
      body: async.when(
        loading: () => const FriendLoader(),
        error: (e, _) => FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: tr("Couldn't load clients."),
          ctaLabel: tr('Try again'),
          onCta: () => ref.invalidate(_clientsProvider),
        ),
        data: (list) {
          if (list.isEmpty) {
            return FriendEmptyState(
              icon: Icons.people_outline_rounded,
              title: trx('Your people will be here', 'ደንበኞችዎ እዚህ ይታያሉ'),
              message: tr('No clients yet. Complete a session to start your list.'),
            );
          }
          return FriendContentWidth(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 8, FriendLayout.horizontal, 32),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final theme = Theme.of(context).textTheme;
                final c = list[i];
                final user = c['user'] as Map<String, dynamic>? ?? const {};
                final last = DateTime.tryParse(c['last_session_at'] as String? ?? '');
                final count = (c['session_count'] as num?)?.toInt() ?? 0;
                return FriendPopIn(
                  index: i,
                  child: FriendChunky(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ClientDetailScreen(user: user, sessionCount: count, lastSessionAt: last),
                      ),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        FriendAvatar(initials: personInitial(user['name'] as String?), size: 52),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(user['name'] as String? ?? tr('Anonymous'), style: theme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(
                                [
                                  count == 1 ? trx('1 session', '1 ቆይታ') : trx('$count sessions', '$count ቆይታዎች'),
                                  if (last != null) trx('last ${trDate('d MMM', last)}', 'መጨረሻ ${trDate('d MMM', last)}'),
                                ].join(' · '),
                                style: theme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 28, color: FriendColors.borderStrong),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
