import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../util/i18n.dart';

/// Android back on a main tab: first press goes to the home tab (or, when
/// already there, says "Press back again to exit"); a second press within
/// two seconds closes the app. Pages opened on top still go back normally.
class DoubleBackToExit extends StatefulWidget {
  const DoubleBackToExit({super.key, required this.child, required this.isHome, required this.goHome});

  final Widget child;
  final bool isHome;
  final VoidCallback goHome;

  @override
  State<DoubleBackToExit> createState() => _DoubleBackToExitState();
}

class _DoubleBackToExitState extends State<DoubleBackToExit> {
  DateTime? _lastBack;

  void _onBack() {
    if (!widget.isHome) {
      widget.goHome();
      return;
    }
    final now = DateTime.now();
    if (_lastBack != null && now.difference(_lastBack!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(coreTr('Press back again to exit')),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: widget.child,
    );
  }
}
