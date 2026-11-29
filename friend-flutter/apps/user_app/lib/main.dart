import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // With nothing to pop, back goes one level up the path (/groups/12 → /groups),
  // and from a top-level page to the home tab.
  FriendBackButton.whenNothingToPop = (context) {
    final router = GoRouter.of(context);
    final path = router.routeInformationProvider.value.uri.path;
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isNotEmpty) parts.removeLast();
    // An id on its own is not a page (/appointments/12 has no screen).
    while (parts.isNotEmpty && int.tryParse(parts.last) != null) {
      parts.removeLast();
    }
    router.go(parts.isNotEmpty ? '/${parts.join('/')}' : '/today');
  };

  runApp(const ProviderScope(child: FriendApp()));
}
