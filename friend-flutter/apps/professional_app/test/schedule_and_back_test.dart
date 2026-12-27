// The schedule saves (and says why when it cannot), one back press never
// closes the app, and upcoming sessions are labelled correctly.

import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_professional/features/availability/availability_screen.dart';
import 'package:friend_professional/features/sessions/session_labels.dart';
import 'package:go_router/go_router.dart';

/// Keeps the schedule the way the real server does.
class _Server implements HttpClientAdapter {
  Map<String, dynamic> schedule = {'hours': [], 'breaks': []};
  final blocks = <Map<String, dynamic>>[];
  int saves = 0;
  bool reject = false;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    ResponseBody json(Object body, [int status = 200]) => ResponseBody.fromString(jsonEncode(body), status, headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
    if (o.path == '/professional/availability/schedule') {
      if (o.method == 'PUT') {
        if (reject) {
          return json({
            'message': 'x',
            'errors': {
              'timezone': ['Choose a valid time zone.'],
            },
          }, 422);
        }
        saves++;
        final sent = (o.data as Map).cast<String, dynamic>();
        schedule = {'hours': sent['hours'], 'breaks': sent['breaks']};
      }
      return json(schedule);
    }
    if (o.method == 'POST') {
      blocks.add({...(o.data as Map).cast<String, dynamic>(), 'id': blocks.length + 1});
      return json({'data': blocks.last}, 201);
    }
    return json({'data': blocks});
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<_Server> openSchedule(WidgetTester tester, {Map<String, dynamic>? schedule}) async {
    tester.view.physicalSize = const Size(400, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = _Server();
    if (schedule != null) server.schedule = schedule;
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
    await tester.pumpWidget(ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: const MaterialApp(home: AvailabilityScreen()),
    ));
    await tester.pumpAndSettle();
    return server;
  }

  Map<String, dynamic> week(List<int> days, {String start = '09:00', String end = '18:00'}) => {
        'hours': [for (final d in days) {'day': d, 'start': start, 'end': end}],
        'breaks': [],
      };

  testWidgets('tapping days opens them with the hours shown, and saves by itself', (tester) async {
    final server = await openSchedule(tester);
    expect(find.textContaining('nobody can book you'), findsOneWidget);
    await tester.tap(find.text('Mon'));
    await tester.tap(find.text('Wed'));
    await tester.pumpAndSettle();
    expect(server.schedule['hours'], week([1, 3])['hours']);
    expect(find.text('Saved'), findsOneWidget);

    await tester.tap(find.text('Mon'));
    await tester.pumpAndSettle();
    expect(server.schedule['hours'], week([3])['hours']);
  });

  testWidgets('a break is added and removed', (tester) async {
    final server = await openSchedule(tester, schedule: week([1, 2]));
    await tester.tap(find.text('Add a break'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(server.schedule['breaks'], [{'start': '13:00', 'end': '14:00'}]);
    expect(find.text('1:00 PM – 2:00 PM'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(server.schedule['breaks'], isEmpty);
  });

  testWidgets('some hours off on one day', (tester) async {
    final server = await openSchedule(tester, schedule: week([1]));
    await tester.tap(find.text('Add time off'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Some hours'));
    await tester.pumpAndSettle();
    // Tomorrow, so the test also passes in the evening.
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    if (tomorrow.month != DateTime.now().month) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('${tomorrow.day}').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final start = DateTime.parse(server.blocks.single['start_at'] as String).toLocal();
    expect((start.day, start.hour), (tomorrow.day, 13));
    expect(find.textContaining('1:00 PM – 3:00 PM'), findsOneWidget);
  });

  testWidgets('different hours per day are shown per day', (tester) async {
    await openSchedule(tester, schedule: {
      'hours': [
        {'day': 1, 'start': '09:00', 'end': '18:00'},
        {'day': 6, 'start': '10:00', 'end': '12:00'},
      ],
      'breaks': [],
    });
    expect(find.text('10:00 AM'), findsOneWidget);
    expect(find.text('Same hours every day'), findsOneWidget);
  });

  testWidgets('a refused save says why and shows what is really saved', (tester) async {
    final server = await openSchedule(tester, schedule: week([1]));
    server.reject = true;
    await tester.tap(find.text('Mon'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a valid time zone.'), findsOneWidget);
    expect(find.textContaining('nobody can book you'), findsNothing);
  });

  testWidgets('back goes up, then needs two presses to exit', (tester) async {
    var exits = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exits++;
      return null;
    });
    late BuildContext page;
    Widget screen(BuildContext c, String name) {
      page = c;
      return Scaffold(body: Text(name));
    }

    final router = GoRouter(routes: [
      ShellRoute(
        builder: (_, _, child) => child,
        routes: [
          GoRoute(path: '/', builder: (c, _) => screen(c, 'home')),
          GoRoute(path: '/sessions', builder: (c, _) => screen(c, 'sessions')),
        ],
      ),
    ]);
    FriendBackButton.whenNothingToPop = (c) => GoRouter.of(c).go('/');
    addTearDown(() => FriendBackButton.whenNothingToPop = null);
    await tester.pumpWidget(MaterialApp.router(
      routerDelegate: router.routerDelegate,
      routeInformationParser: router.routeInformationParser,
      routeInformationProvider: router.routeInformationProvider,
      onNavigationNotification: keepBackButton,
      backButtonDispatcher: AkililBackDispatcher(
        navigatorKey: router.routerDelegate.navigatorKey,
        currentPath: () => router.routerDelegate.currentConfiguration.uri.path,
        exitPaths: const {'/'},
        isLocked: () => false,
      ),
    ));
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
    }

    // Another tab: home first.
    router.go('/sessions');
    await tester.pumpAndSettle();
    await back();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(exits, 0);

    // A dialog closes before anything else.
    showDialog<void>(context: page, builder: (_) => const Text('dialog')).ignore();
    await tester.pumpAndSettle();
    await back();
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
    expect(exits, 0);

    await back();
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(exits, 0);

    // Too slow: that was a first press again.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2100)));
    await back();
    expect(exits, 0);
    await back();
    expect(exits, 1);
    await tester.pumpAndSettle();
  });

  group('session labels', () {
    Map<String, dynamic> appt(Duration fromNow, {String status = 'confirmed', String? join}) => {
          'scheduled_at': DateTime.now().add(fromNow).toUtc().toIso8601String(),
          'duration_minutes': 50,
          'status': status,
          'join_state': ?join,
        };

    test('a confirmed session whose room has locked is past', () {
      expect(isUpcomingSession(appt(const Duration(days: -3), join: 'ended')), isFalse);
      expect(sessionStatus(appt(const Duration(days: -3), join: 'ended')).$1, 'Ended');
      expect(isUpcomingSession(appt(const Duration(minutes: -10), status: 'in_progress', join: 'open')), isTrue);
    });

    test('upcoming sessions say when they start', () {
      expect(sessionStatus(appt(const Duration(days: 4), join: 'early')).$1, 'In 4 days');
      expect(sessionStatus(appt(const Duration(days: 2), status: 'pending', join: 'early')).$1, 'Awaiting confirmation');
      expect(sessionCountdown(DateTime.now().add(const Duration(minutes: 25))), 'In 25 min');
      expect(sessionCountdown(DateTime.now()), 'Now');
    });

    test('a child session names the child', () {
      expect(sessionFormat({'care_format': 'child', 'dependent': {'name': 'Liya'}}), 'Session for Liya');
      expect(sessionFormat({'care_format': 'teen'}), 'Teen session');
    });
  });
}
