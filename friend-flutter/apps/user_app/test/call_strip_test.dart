import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:friend_user/app.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  testWidgets('"Join now" goes away as soon as the call opens, and back when it closes', (tester) async {
    final start = DateTime.now().toUtc();
    final session = UpcomingSession(
        id: 7, startsAt: start, opensAt: start.subtract(const Duration(minutes: 15)), closesAt: start.add(const Duration(hours: 1)),
        withName: 'Selam', status: 'in_progress');
    // Same shape as the app: tabs, with the call opened on top of them.
    final router = GoRouter(initialLocation: '/list', routes: [
      ShellRoute(builder: (_, _, child) => Scaffold(body: child), routes: [
        GoRoute(path: '/list', builder: (_, _) => const Text('list')),
      ]),
      GoRoute(path: '/appointments/:id/room', builder: (_, _) => const Scaffold(body: Text('call'))),
    ]);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      builder: (_, child) => SessionReminderHost(
        signedIn: true,
        inCall: () => inCallPage(router),
        moves: router.routerDelegate,
        load: () async => [session],
        onJoin: (_) => router.push('/appointments/7/room'),
        child: child!,
      ),
    ));
    await settle(tester);
    await tester.tap(find.text('Join now'));
    await settle(tester);
    expect(find.text('call'), findsOneWidget);
    expect(pageOnTop(router), '/appointments/7/room');
    expect(find.text('Join now'), findsNothing);
    router.pop();
    await settle(tester);
    expect(find.text('Join now'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  });
}
