import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../sessions/booking_requests.dart';
import 'pro_stitch_chrome.dart';

/// The five tabs: content above, docked tab bar below.
class MainShell extends ConsumerWidget {
  const MainShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _sessions = 1;

  void _open(int i) {
    // Tapping the tab you are on goes back to its first page.
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
    Freshness.instance.refresh(olderThan: Freshness.staleAfter);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(bookingRequestsProvider) ?? const [];
    // The Sessions page has the requests themselves, with the buttons.
    final strip = requests.isNotEmpty && shell.currentIndex != _sessions;
    return Material(
      color: FriendColors.background,
      child: Column(
        children: [
          if (strip) BookingRequestStrip(requests: requests, onOpen: () => context.go('/sessions')),
          // Same place in the tree with and without the strip, so the tabs
          // are not built again when a request comes in.
          Expanded(
            child: MediaQuery.removePadding(context: context, removeTop: strip, child: TabStage(child: shell)),
          ),
          ProStitchBottomNav(
            requests: requests.length,
            unread: ref.watch(unreadMessagesProvider),
            selectedIndex: shell.currentIndex,
            onSelected: _open,
          ),
        ],
      ),
    );
  }
}
