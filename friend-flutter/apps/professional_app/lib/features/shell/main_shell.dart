import 'package:friend_professional/l10n/tr.dart';
import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'pro_stitch_chrome.dart';

/// Tab shell: content above, docked tab bar below.
class MainShell extends StatelessWidget {
  MainShell({super.key, required this.child});
  final Widget child;

  static List<_NavTab> get _tabs => <_NavTab>[
    _NavTab('/', tr('Today')),
    _NavTab('/sessions', tr('Sessions')),
    _NavTab('/groups', tr('Groups')),
    _NavTab('/availability', tr('Schedule')),
    _NavTab('/profile', tr('Profile')),
  ];

  int _indexFor(String location) {
    if (location.startsWith('/sessions')) return 1;
    if (location.startsWith('/groups')) return 2;
    if (location.startsWith('/availability')) return 3;
    if (location.startsWith('/profile') || location.startsWith('/clients')) {
      return 4;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = _indexFor(location);
    bool hides(String l) =>
        l.startsWith('/recipes') ||
        l.startsWith('/live') ||
        l.startsWith('/care-settings') ||
        l.contains('/host') ||
        l.contains('/notes') ||
        l.contains('/room') ||
        RegExp(r'^/messages/\d').hasMatch(l);
    return DoubleBackToExit(
      isHome: index == 0,
      goHome: () => context.go('/'),
      child: Material(
        color: FriendColors.background,
        child: Column(
          children: [
            Expanded(child: child),
            // Pages opened on top (hosting a call) keep the tab's location,
            // so follow the router's top page as well.
            ListenableBuilder(
              listenable: GoRouter.of(context).routerDelegate,
              builder: (context, _) {
                final config = GoRouter.of(
                  context,
                ).routerDelegate.currentConfiguration;
                final top = config.isEmpty
                    ? location
                    : config.last.matchedLocation;
                if (hides(location) || hides(top))
                  return const SizedBox.shrink();
                return ProStitchBottomNav(
                  selectedIndex: index,
                  onSelected: (i) => context.go(_tabs[i].path),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTab {
  const _NavTab(this.path, this.label);
  final String path;
  final String label;
}
