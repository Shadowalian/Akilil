import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../reminders/push_notices.dart';

/// Moving between pages must not ask the server for everything again. A page's
/// data is kept once loaded, and fetched anew only when there is a reason:
/// something was changed or sent, a notice arrived, the app comes back after a
/// while, or the page is opened again after [staleAfter].
class Freshness {
  Freshness._();
  static final instance = Freshness._();

  static const staleAfter = Duration(minutes: 2);

  final _kept = <_Kept>{};

  /// Goes up shortly after something was saved from this phone.
  final saved = ValueNotifier<int>(0);
  AppLifecycleListener? _life;
  Timer? _soon;

  void _watchPhone() {
    if (_life != null) return;
    _life = AppLifecycleListener(onResume: () => refresh(olderThan: const Duration(minutes: 1)));
    PushNotices.instance.arrived.addListener(refresh);
  }

  /// Fetches again what is on screen and older than [olderThan]; forgets what
  /// is not on screen. The old content stays visible meanwhile.
  void refresh({Duration olderThan = Duration.zero}) {
    final limit = DateTime.now().subtract(olderThan);
    for (final k in _kept.toList()) {
      if (k.failed || !k.at.isAfter(limit)) k.stale();
    }
  }

  /// Something was saved. Waits a moment, so a page that refreshes itself
  /// after saving is not fetched twice.
  void changed() {
    final at = DateTime.now();
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 400), () {
      refresh(olderThan: DateTime.now().difference(at));
      saved.value++;
    });
  }

  /// Another person may sign in on this phone: keep nothing.
  void forgetAll() {
    _soon?.cancel();
    refresh();
  }
}

class _Kept {
  _Kept(this.stale);
  final void Function() stale;
  final at = DateTime.now();
  var failed = false;
}

extension KeepFresh<T> on AutoDisposeRef<AsyncValue<T>> {
  /// First line of a provider that loads a page. See [Freshness].
  void keepFresh() {
    final fresh = Freshness.instance.._watchPhone();
    final link = keepAlive();
    var watched = true;
    Timer? forget;
    final kept = _Kept(() => watched ? invalidateSelf() : link.close());
    fresh._kept.add(kept);
    listenSelf((_, next) {
      kept.failed = next.hasError && !next.isLoading;
      if (kept.failed && !watched) link.close();
    });
    onCancel(() {
      watched = false;
      // A page that failed to load tries again when it is next opened.
      if (kept.failed) return link.close();
      forget = Timer(Freshness.staleAfter, link.close);
    });
    onResume(() {
      watched = true;
      forget?.cancel();
    });
    onDispose(() {
      forget?.cancel();
      fresh._kept.remove(kept);
    });
  }
}
