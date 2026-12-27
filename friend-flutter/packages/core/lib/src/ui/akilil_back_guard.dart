import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../util/i18n.dart';
import 'candy_widgets.dart';

/// The Android back button for both apps, passed to `MaterialApp.router`.
///
/// Back closes whatever is on top (dialog, sheet, page), then goes one level
/// up towards the home tab. On the home tab, and on the sign-in screens,
/// leaving takes two presses within two seconds.
///
/// This has to be the app's back button dispatcher: a `PopScope` around the
/// router sits outside every page and is never asked.
class AkililBackDispatcher extends RootBackButtonDispatcher {
  AkililBackDispatcher({
    required this.navigatorKey,
    required this.currentPath,
    required this.exitPaths,
    required this.isLocked,
  });

  static const exitWindow = Duration(seconds: 2);

  final GlobalKey<NavigatorState> navigatorKey;

  /// Path of the page on screen, e.g. `/today`.
  final String Function() currentPath;

  /// Pages with nothing above them: the home tab and the sign-in screens.
  final Set<String> exitPaths;

  /// While the lock screen covers the app, back must not move the page
  /// hidden behind it.
  final bool Function() isLocked;

  DateTime? _armedAt;

  /// Returning false lets Flutter close the app.
  @override
  Future<bool> didPopRoute() async {
    if (isLocked()) return _secondPressExits();

    if (await super.didPopRoute()) {
      _armedAt = null;
      return true;
    }
    if (exitPaths.contains(currentPath())) return _secondPressExits();

    _armedAt = null;
    final context = navigatorKey.currentContext;
    if (context != null && context.mounted) {
      FriendBackButton.whenNothingToPop?.call(context);
    }
    return true;
  }

  bool _secondPressExits() {
    final now = DateTime.now();
    final armedAt = _armedAt;
    if (armedAt != null && now.difference(armedAt) < exitWindow) {
      _armedAt = null;
      return false;
    }
    _armedAt = now;
    HapticFeedback.selectionClick();
    final context = navigatorKey.currentContext;
    if (context != null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(coreTr('Press back again to exit')),
          duration: exitWindow,
        ));
    }
    return true;
  }
}

/// For `MaterialApp.router(onNavigationNotification: …)`. Newer Android
/// versions close the app themselves when Flutter says there is nothing to
/// pop, so always claim the back button; [AkililBackDispatcher] decides.
bool keepBackButton(NavigationNotification _) {
  if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.detached) {
    SystemNavigator.setFrameworkHandlesBack(true);
  }
  return true;
}
