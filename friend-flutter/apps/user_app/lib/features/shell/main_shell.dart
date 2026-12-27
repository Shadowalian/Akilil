import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../../l10n/app_locale.dart';

/// Authenticated shell — page canvas and the docked tab bar.
/// No Scaffold bottom chrome (that was painting the full-width block).
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _open(int i) {
    // Tapping the tab you are on goes back to its first page.
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
    Freshness.instance.refresh(olderThan: Freshness.staleAfter);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final unread = ref.watch(unreadMessagesProvider);

    final tabs = <FriendDockItem>[
      FriendDockItem(
        path: '/today',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: s.home,
      ),
      FriendDockItem(
        path: '/',
        icon: Icons.travel_explore_outlined,
        selectedIcon: Icons.travel_explore_rounded,
        label: s.exploreNav,
      ),
      FriendDockItem(
        path: '/appointments',
        icon: Icons.videocam_outlined,
        selectedIcon: Icons.videocam_rounded,
        label: s.sessions,
      ),
      FriendDockItem(
        path: '/journal',
        icon: Icons.menu_book_outlined,
        selectedIcon: Icons.menu_book_rounded,
        label: s.journal,
      ),
      FriendDockItem(
        path: '/profile',
        icon: Icons.person_outline_rounded,
        selectedIcon: Icons.person_rounded,
        label: s.profile,
        // Messages open from Profile.
        badge: unread,
      ),
    ];

    // Material ancestor: without it every Text in the shell falls back to
    // the debug style (yellow double underline).
    return Material(
      color: FriendColors.background,
      child: Column(
        children: [
          // The router insets every page but Home, whose sky runs under the
          // status bar.
          Expanded(child: TabStage(child: SafeArea(top: false, bottom: false, child: shell))),
          FriendFloatingDock(items: tabs, selectedIndex: shell.currentIndex, onSelected: _open),
        ],
      ),
    );
  }
}
