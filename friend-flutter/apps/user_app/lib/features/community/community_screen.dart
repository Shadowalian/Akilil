import 'package:friend_user/l10n/tr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../../router.dart';

final _channelsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.keepFresh();
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>('/community/channels');
  return ((res.data?['data'] as List?) ?? const [])
      .cast<Map<String, dynamic>>();
});

/// Mindful community — soft circle cards.
class CommunityScreen extends ConsumerWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_channelsProvider);

    return FriendPageScaffold(
      eyebrow: tr('Community'),
      title: tr('Circles'),
      subtitle: tr('Rooms where nobody has to explain themselves.'),
      onRefresh: () async => ref.invalidate(_channelsProvider),
      body: async.when(
        loading: () => const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (_, __) => FriendEmptyState(
          icon: Icons.cloud_off_outlined,
          title: trx("Couldn't load circles", 'ክበቦችን መጫን አልተቻለም'),
          message: tr('Check your connection and try again.'),
          ctaLabel: tr('Retry'),
          onCta: () => ref.invalidate(_channelsProvider),
        ),
        data: (channels) {
          if (channels.isEmpty) {
            return FriendEmptyState(
              icon: Icons.groups_outlined,
              title: tr('No circles yet'),
              message:
                  tr('There are no circles right now. Your journal is a good place to write it down in the meantime.'),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _HowCirclesWork(),
              const SizedBox(height: 16),
              for (final c in channels) ...[
                _ChannelTile(channel: c),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
              const _VentCard(),
            ],
          );
        },
      ),
    );
  }
}

/// Answers "how do I get in?" before anyone has to ask.
class _HowCirclesWork extends StatelessWidget {
  const _HowCirclesWork();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: FriendColors.aquaDeep),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary))),
            ],
          ),
        );
    return CandyCard(
      tint: FriendColors.aqua,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('How circles work'), style: theme.textTheme.titleSmall),
          line(Icons.touch_app_outlined, tr('Tap a circle to join it. You can read and post straight away.')),
          line(Icons.badge_outlined, tr('Others see your first name only.')),
          line(Icons.flag_outlined, tr('Moderators review anything that is reported.')),
        ],
      ),
    );
  }
}

/// Vent is not a circle: it is a private page nobody else ever sees.
class _VentCard extends StatelessWidget {
  const _VentCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CandyCard(
      onTap: () => context.push(AppRoutes.vents),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const FriendIconTile(icon: Icons.lock_outline_rounded, color: FriendColors.lavender, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Vent privately'), style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  tr('Need to get something off your chest without anyone reading it? Write it here. Only you can see it, nobody replies, and you can delete it any time.'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: FriendColors.textMuted),
        ],
      ),
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({required this.channel});
  final Map<String, dynamic> channel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = channel['name'] as String? ?? tr('Circle');
    final description = channel['description'] as String?;
    final members = (channel['member_count'] as num?)?.toInt();
    final isPrivate = channel['is_private'] == true;

    return CandyCard(
      onTap: () => context.push('${AppRoutes.community}/${channel['id']}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          FriendIconTile(icon: isPrivate ? Icons.lock_outline_rounded : Icons.forum_outlined, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (description != null && description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: FriendColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (members != null) ...[
            const SizedBox(width: 10),
            Text(trx('$members members', '$members አባላት'), style: theme.textTheme.labelSmall),
          ],
          const Icon(Icons.chevron_right_rounded, color: FriendColors.textMuted),
        ],
      ),
    );
  }
}
