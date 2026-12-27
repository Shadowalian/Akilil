import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/core.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/language.dart';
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
    exitPaths: const {'/', '/login', '/2fa-setup'},
    isLocked: () =>
        ref.read(appLockProvider) &&
        ref.read(authControllerProvider).isAuthenticated == true,
  );
});

/// Top-level Akilil professional app widget.
///
/// Shares the design system, Amharic support and auto-lock security with the
/// client app.
class FriendProApp extends ConsumerWidget {
  const FriendProApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final lang = ref.watch(proLanguageProvider);
    trAmharic = lang == ProLanguage.am;
    coreTr = tr;
    coreLanguageCode = lang.code;

    return MaterialApp.router(
      title: tr('Akilil Pro'),
      debugShowCheckedModeBanner: false,
      theme: FriendAppTheme.light(),
      themeMode: ThemeMode.light,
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
      // Scaffolds are transparent by design; give every page the brand canvas.
      // 12-hour clock everywhere, time pickers included, whatever the phone is set to.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: ColoredBox(
          color: FriendColors.background,
          child: _AppLockWrapper(
            child: KeyedSubtree(
              key: ValueKey(lang),
              child: ServerConnectionBanner(
                child: SessionReminderHost(
                  signedIn: ref.watch(authControllerProvider.select((c) => c.isAuthenticated == true)),
                  inCall: () => inCallPage(router),
                  moves: router.routerDelegate,
                  load: () => _upcomingSessions(ref),
                  onJoin: (id) => _joinSession(router, id),
                  registerDevice: (device) => ref.read(dioProvider).post<void>('/device-tokens', data: device),
                  onNotice: (data) => _openNotice(ref, router, data),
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
  r'^/(sessions/\d+/host|live/\d+/host|groups/meetings/\d+/host)',
);

Future<List<UpcomingSession>> _upcomingSessions(WidgetRef ref) async {
  final now = DateTime.now().toUtc();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/professional/appointments', queryParameters: {
    // Long enough back to include one that is running now.
    'starts_after': now.subtract(const Duration(hours: 4)).toIso8601String(),
    'ends_before': now.add(const Duration(days: 14)).toIso8601String(),
    'per_page': 100,
  });
  return [
    for (final a in (res.data?['data'] as List? ?? const []).whereType<Map>())
      ?UpcomingSession.fromApi(Map<String, dynamic>.from(a), nameKey: 'client'),
  ];
}

/// Where a tapped notification leads.
void _openNotice(WidgetRef ref, GoRouter router, Map<String, dynamic> data) {
  if (inCallPage(router)) return;
  final auth = ref.read(authControllerProvider);
  if (auth.mustApply) {
    // Probably the decision on their application; the router does the rest.
    auth.refreshUser().ignore();
    return;
  }
  final id = data['appointment_id'];
  final path = switch (data['type']) {
    'reminder_10m' || 'session_started' when id != null => '/sessions/$id/host',
    'new_message' => data['conversation_id'] == null ? '/messages' : '/messages/${data['conversation_id']}',
    'payout_processed' => '/earnings',
    'professional_verified' || 'admin_message' => '/',
    _ => '/sessions',
  };
  if (pageOnTop(router) == path) return;
  // Calls and chats open over the page you are on; the rest is a place in the
  // tabs. (Pushing a tab page over a full-screen one would build the tabs twice.)
  RegExp(r'^/(messages/\d|sessions/\d+/host)').hasMatch(path) ? router.push(path) : router.go(path);
}

void _joinSession(GoRouter router, int id) {
  // Never open a second room on top of a running call.
  if (inCallPage(router)) return;
  final path = '/sessions/$id/host';
  if (pageOnTop(router) != path) router.push(path);
}

/// Observes lifecycle events to auto-lock the therapist app when it goes
/// to background, protecting confidential client PHI.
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
    if (!isLoggedIn) return;

    final lock = ref.read(appLockProvider.notifier);
    // Hosting a session or a live stream is not leaving Akilil.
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
        if (isLocked && isLoggedIn)
          const Positioned.fill(child: AppLockScreen()),
      ],
    );
  }
}
