import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:core/core.dart';

/// Shared chrome for Akilil Pro, built on the core design system.

/// Top or bottom bar surface: white with one hairline.
class ProStitchGlassBar extends StatelessWidget {
  const ProStitchGlassBar({super.key, required this.child, this.top = true});

  final Widget child;
  final bool top;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: FriendColors.background,
        border: Border(
          bottom: top ? const BorderSide(color: FriendColors.border, width: 2) : BorderSide.none,
          top: top ? BorderSide.none : const BorderSide(color: FriendColors.border, width: 2),
        ),
      ),
      child: child,
    );
  }
}

/// Emergency shortcut. Opens a sheet with the Ethiopian emergency numbers,
/// each one tap to call.
class ProSosButton extends StatelessWidget {
  const ProSosButton({super.key, this.compact = false});

  final bool compact;

  static Future<void> _call(String number) async {
    final uri = Uri.parse('tel:$number');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  void _showCrisisSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        Widget line(String number, String label) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const FriendIconTile(icon: Icons.call_rounded, color: FriendColors.error, size: 40),
              title: Text(label, style: theme.textTheme.titleSmall),
              subtitle: Text(number, style: theme.textTheme.bodySmall?.copyWith(fontFeatures: friendTabular)),
              trailing: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: FriendColors.error,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: () => _call(number),
                child: Text(tr('Call')),
              ),
            );
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('Crisis support'), style: theme.textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(
                  tr('If you or a client are in immediate danger, contact local emergency services. '
                      'Document the incident per your clinic protocol.'),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                line('907', tr('Ambulance')),
                line('991', tr('Police')),
                line('939', tr('Fire and emergency')),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => FriendSosChip(onTap: () => _showCrisisSheet(context));
}

/// Wordmark used at the top of the Pro app.
class ProWordmark extends StatelessWidget {
  const ProWordmark({super.key, this.onSky = false});

  /// White lettering and a yellow badge, for use over the scene.
  final bool onSky;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AkililMark(size: 28, ring: onSky ? Colors.white : FriendColors.aqua),
        const SizedBox(width: 8),
        Text(
          tr('Akilil'),
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: onSky ? Colors.white : FriendColors.textPrimary),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: onSky ? FriendColors.accent : FriendColors.primary, borderRadius: BorderRadius.circular(8)),
          child: Text(
            'Pro',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: onSky ? FriendColors.onAccent : Colors.white),
          ),
        ),
      ],
    );
  }
}

/// Bar on the Today tab, over the sky: wordmark, SOS, your initial.
class ProStitchCommandHeader extends StatelessWidget {
  const ProStitchCommandHeader({super.key, this.onAvatarTap, this.avatarInitial});

  final VoidCallback? onAvatarTap;
  final String? avatarInitial;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: ProWordmark(onSky: true)),
        ),
        const SizedBox(width: 8),
        const ProSosButton(compact: true),
        const SizedBox(width: 10),
        Semantics(
          button: true,
          label: tr('Profile'),
          child: GestureDetector(
            onTap: onAvatarTap,
            child: FriendAvatar(size: 42, initials: personInitial(avatarInitial, 'P')),
          ),
        ),
      ],
    );
  }
}

/// Header on a client's record: back, title, privacy note, SOS.
class ProStitchDossierHeader extends StatelessWidget {
  const ProStitchDossierHeader({super.key, required this.onBack, this.avatarInitial});

  final VoidCallback onBack;
  final String? avatarInitial;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final theme = Theme.of(context);
    return ProStitchGlassBar(
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, top + 8, FriendLayout.horizontal, 8),
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              FriendBackButton(onPressed: onBack),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(tr('Client record'), style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Row(
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 12, color: FriendColors.textMuted),
                        const SizedBox(width: 4),
                        Text(tr('Private'), style: theme.textTheme.labelSmall),
                      ],
                    ),
                  ],
                ),
              ),
              const ProSosButton(compact: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// The standard Pro card. Same as the client card.
class ProStitchCard extends StatelessWidget {
  const ProStitchCard({super.key, required this.child, this.padding, this.elevated = false});

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: CandyCard(padding: padding ?? const EdgeInsets.all(16), child: child),
    );
  }
}

/// Small grey label above a group of content. Sentence case.
class ProStitchMicroLabel extends StatelessWidget {
  const ProStitchMicroLabel(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color ?? FriendColors.textMuted),
    );
  }
}

/// "Live" status chip.
class ProStitchLivePill extends StatelessWidget {
  const ProStitchLivePill({super.key, required this.label, this.pulse = true});

  final String label;
  final bool pulse;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: FriendColors.accentLight, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pulse) ...[const FriendLivePulse(size: 6), const SizedBox(width: 4)],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(color: FriendColors.live),
          ),
        ],
      ),
    );
  }
}

/// Bottom tab bar for the Pro app.
class ProStitchBottomNav extends StatelessWidget {
  const ProStitchBottomNav({super.key, required this.selectedIndex, required this.onSelected, this.requests = 0, this.unread = 0});

  /// Bookings waiting for an answer, shown on the Sessions tab.
  final int requests;

  /// Unread messages, shown on Profile, where Messages opens from.
  final int unread;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  List<FriendDockItem> get items => [
        FriendDockItem(path: '/', icon: Icons.today_outlined, selectedIcon: Icons.home_rounded, label: tr('Today')),
        FriendDockItem(path: '/sessions', icon: Icons.videocam_outlined, selectedIcon: Icons.videocam_rounded, label: tr('Sessions'), badge: requests),
        FriendDockItem(path: '/groups', icon: Icons.groups_2_outlined, selectedIcon: Icons.groups_2_rounded, label: tr('Groups')),
        FriendDockItem(
          path: '/availability',
          icon: Icons.calendar_month_outlined,
          selectedIcon: Icons.calendar_month_rounded,
          label: tr('Schedule'),
        ),
        FriendDockItem(path: '/profile', icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded, label: tr('Profile'), badge: unread),
      ];

  @override
  Widget build(BuildContext context) {
    return FriendFloatingDock(items: items, selectedIndex: selectedIndex, onSelected: onSelected);
  }
}

/// "Dr. Hanna Tesfaye" → "Dr. Hanna"; "Selam Bekele" → "Selam".
String proShortName(String full) {
  final parts = full.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  const titles = {'dr', 'dr.', 'abba', 'aba', 'chef', 'w/ro', 'ato', 'pastor', 'sheikh', 'prof', 'prof.'};
  if (parts.length > 1 && titles.contains(parts.first.toLowerCase())) return '${parts[0]} ${parts[1]}';
  return parts.first;
}
