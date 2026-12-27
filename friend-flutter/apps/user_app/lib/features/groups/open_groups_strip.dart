import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../l10n/tr.dart';

/// Open groups, either one professional's or one pillar's.
typedef _GroupQuery = ({int? professionalUserId, String? category});

final _openGroupsProvider =
    FutureProvider.autoDispose.family<List<Map<String, dynamic>>, _GroupQuery>((ref, q) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/therapy-groups', queryParameters: {
    'discover': true,
    'per_page': 10,
    if (q.professionalUserId != null) 'professional_user_id': q.professionalUserId,
    if (q.category != null) 'category': q.category,
  });
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

/// A short, scrollable row of open groups. Renders nothing when there are none,
/// so it can sit on any page without leaving a gap.
class OpenGroupsStrip extends ConsumerWidget {
  const OpenGroupsStrip({super.key, this.professionalUserId, this.category, required this.title, this.padding = EdgeInsets.zero});

  final int? professionalUserId;
  final String? category;
  final String title;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(_openGroupsProvider((professionalUserId: professionalUserId, category: category))).valueOrNull ?? const [];
    if (groups.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FriendSectionLabel(title),
          SizedBox(
            height: 128,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: groups.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final g = groups[i];
                final price = (g['price_cents'] as num?)?.toInt() ?? 0;
                final members = (g['member_count'] as num?)?.toInt() ?? 0;
                final max = (g['max_members'] as num?)?.toInt();
                return SizedBox(
                  width: 220,
                  child: CandyCard(
                    onTap: () => context.push('/groups/${g['id']}'),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const FriendIconTile(icon: Icons.groups_2_rounded, size: 32, soft: true),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(g['title'] as String? ?? tr('Group'),
                                  style: theme.textTheme.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                            ),
                          ],
                        ),
                        const Spacer(),
                        if (professionalUserId == null)
                          Text((g['professional'] as Map?)?['name'] as String? ?? '',
                              style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(
                          '${max != null ? '$members / $max' : '$members'} ${tr('members')} · '
                          '${price > 0 ? formatMoney(price, g['currency'] as String? ?? 'ETB') : tr('Free')}',
                          style: theme.textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
