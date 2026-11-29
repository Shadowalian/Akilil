import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../networking/api_client.dart';
import '../theme/design_tokens.dart';

/// What the Akilil team has switched on in the admin panel
/// (GET /api/platform-status). Failing to load is not an error the person
/// needs to see, so it resolves to "no notice".
class PlatformStatus {
  const PlatformStatus({
    this.notice,
    this.registrationsOpen = true,
    this.professionalSignupsOpen = true,
    this.maxSessionCents,
    this.maxGroupSeatCents,
  });

  final String? notice;
  final bool registrationsOpen;
  final bool professionalSignupsOpen;

  /// The most a professional may charge, set by Akilil.
  final int? maxSessionCents;
  final int? maxGroupSeatCents;

  factory PlatformStatus.fromJson(Map<String, dynamic> j) => PlatformStatus(
        notice: (j['notice'] as String?)?.trim().isEmpty ?? true ? null : (j['notice'] as String).trim(),
        registrationsOpen: j['registrations_open'] != false,
        professionalSignupsOpen: j['professional_signups_open'] != false,
        maxSessionCents: (j['max_session_cents'] as num?)?.toInt(),
        maxGroupSeatCents: (j['max_group_seat_cents'] as num?)?.toInt(),
      );
}

final platformStatusProvider = FutureProvider<PlatformStatus>((ref) async {
  try {
    final res = await ref.watch(dioProvider).get<Map<String, dynamic>>('/platform-status');
    return PlatformStatus.fromJson(res.data ?? const {});
  } catch (_) {
    return const PlatformStatus();
  }
});

/// A calm banner for notices such as planned maintenance. Renders nothing
/// when there is no notice.
class PlatformNoticeBanner extends ConsumerWidget {
  const PlatformNoticeBanner({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = ref.watch(platformStatusProvider).valueOrNull?.notice;
    if (notice == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: FriendColors.accentLight,
            borderRadius: BorderRadius.circular(FriendRadii.medium),
            border: Border.all(color: FriendColors.accent.withValues(alpha: 0.5)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.campaign_rounded, size: 20, color: FriendColors.accentDeep),
              const SizedBox(width: 10),
              Expanded(
                child: Text(notice, style: theme.textTheme.bodyMedium?.copyWith(color: FriendColors.ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
