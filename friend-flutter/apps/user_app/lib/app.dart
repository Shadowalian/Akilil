import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/core.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_locale.dart';
import 'l10n/tr.dart';
import 'router.dart';
import 'features/auth/app_lock_controller.dart';
import 'features/auth/app_lock_screen.dart';
import 'features/auth/auth_controller.dart';

/// Android back button: up one level at a time, twice on the home tab to exit.
final _backDispatcherProvider = Provider<AkililBackDispatcher>((ref) {
  final router = ref.watch(routerProvider);
  return AkililBackDispatcher(
    navigatorKey: router.routerDelegate.navigatorKey,
    currentPath: () => router.routerDelegate.currentConfiguration.uri.path,
    exitPaths: const {'/today', '/welcome', '/login', '/2fa-setup'},
    isLocked: () =>
        ref.read(appLockProvider) &&
        ref.read(authControllerProvider).isAuthenticated == true,
  );
});

/// Top-level Akilil user app.
///
/// Amharic is handled by our string table + bundled Noto Sans Ethiopic.
/// Material/Cupertino stay on English — Flutter has no `am` Material delegate.
class FriendApp extends ConsumerWidget {
  const FriendApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final lang = ref.watch(localeControllerProvider);
    trAmharic = lang == AppLanguage.am;
    coreTr = tr;
    coreLanguageCode = lang.code;
    final theme = FriendAppTheme.light();

    return MaterialApp.router(
      title: 'Akilil',
      debugShowCheckedModeBanner: false,
      theme: theme,
      themeMode: ThemeMode.light,
      // Flutter ships Amharic for its own widgets (date picker, dialogs).
      locale: lang.locale,
      supportedLocales: const [Locale('en'), Locale('am')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerDelegate: router.routerDelegate,
      routeInformationParser: router.routeInformationParser,
      routeInformationProvider: router.routeInformationProvider,
      backButtonDispatcher: ref.watch(_backDispatcherProvider),
      onNavigationNotification: keepBackButton,
      // 12-hour clock everywhere, time pickers included, whatever the phone is set to.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: ColoredBox(
          color: FriendColors.background,
          // Re-key on language so every screen re-reads its copy.
          child: KeyedSubtree(
            key: ValueKey(lang),
            child: _AppLockWrapper(
              child: ServerConnectionBanner(
                child: SessionReminderHost(
                  signedIn: ref.watch(authControllerProvider.select((c) => c.isAuthenticated == true)),
                  inCall: () => inCallPage(router),
                  moves: router.routerDelegate,
                  load: () => _upcomingSessions(ref),
                  onJoin: (id) => _joinSession(router, id),
                  registerDevice: (device) => ref.read(dioProvider).post<void>('/device-tokens', data: device),
                  onNotice: (data) => _openNotice(router, data),
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The page on top. `uri` alone would name the page *under* a pushed one.
String pageOnTop(GoRouter router) {
  final pages = router.routerDelegate.currentConfiguration;
  return pages.isEmpty ? '' : pages.last.matchedLocation;
}

bool inCallPage(GoRouter router) => CallDevice.active || _inCallPath.hasMatch(pageOnTop(router));

/// Pages where a call fills the screen.
final _inCallPath = RegExp(
  r'^/(appointments/\d+/room|live/\d|groups/meetings/\d)',
);

Future<List<UpcomingSession>> _upcomingSessions(WidgetRef ref) async {
  final now = DateTime.now().toUtc();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/appointments', queryParameters: {
    // Long enough back to include one that is running now.
    'from': now.subtract(const Duration(hours: 4)).toIso8601String(),
    'to': now.add(const Duration(days: 14)).toIso8601String(),
    'per_page': 100,
  });
  return [
    for (final a in (res.data?['data'] as List? ?? const []).whereType<Map>())
      ?UpcomingSession.fromApi(Map<String, dynamic>.from(a), nameKey: 'professional'),
  ];
}

/// Calls and chats open over the page you are on; the rest is a place in the
/// tabs, so go there. (Pushing a tab page over a full-screen one would build
/// the tabs twice.)
void _show(GoRouter router, String path) {
  if (pageOnTop(router) == path) return;
  RegExp(r'^/(messages/\d|appointments/\d+/room)').hasMatch(path) ? router.push(path) : router.go(path);
}

/// Where a tapped notification leads.
void _openNotice(GoRouter router, Map<String, dynamic> data) {
  if (inCallPage(router)) return;
  final id = data['appointment_id'];
  final path = switch (data['type']) {
    'reminder_10m' || 'session_started' when id != null => '/appointments/$id/room',
    'new_message' => data['conversation_id'] == null ? '/messages' : '/messages/${data['conversation_id']}',
    'group_invitation' => data['group_id'] == null ? '/groups' : '/groups/${data['group_id']}',
    'reminder_24h' || 'reminder_1h' || 'booking_confirmed' || 'booking_declined' || 'booking_cancelled' => '/appointments',
    _ => '/notifications',
  };
  _show(router, path);
}

void _joinSession(GoRouter router, int id) {
  // Never open a second room on top of a running call.
  if (inCallPage(router)) return;
  final path = '/appointments/$id/room';
  if (pageOnTop(router) != path) router.push(path);
}

/// Wraps the entire app. Observes lifecycle events to auto-lock the app when
/// it goes to background, and shows [AppLockScreen] as a full overlay when
/// the session is locked.
class _AppLockWrapper extends ConsumerStatefulWidget {
  const _AppLockWrapper({required this.child});
  final Widget child;

  @override
  ConsumerState<_AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends ConsumerState<_AppLockWrapper>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isLoggedIn = ref.read(authControllerProvider).isAuthenticated == true;
    if (!isLoggedIn) return; // don't lock on the auth screens

    final lock = ref.read(appLockProvider.notifier);
    // A video session or live room hands the screen to the camera, picture-
    // in-picture or a headset; that is not leaving Akilil.
    if (inCallPage(ref.read(routerProvider))) {
      lock.cancelPending();
      return;
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      lock.backgrounded();
    } else if (state == AppLifecycleState.resumed) {
      lock.resumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLocked = ref.watch(appLockProvider);
    final isLoggedIn = ref.watch(
      authControllerProvider.select((c) => c.isAuthenticated == true),
    );

    return Stack(
      children: [
        widget.child,
        // Show lock screen as a full overlay when locked AND logged in.
        if (isLocked && isLoggedIn)
          const Positioned.fill(child: AppLockScreen()),
      ],
    );
  }
}
