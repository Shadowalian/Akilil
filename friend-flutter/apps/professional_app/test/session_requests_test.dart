// Free sessions ask the professional first. Paid ones can only be cancelled
// with a full refund, never declined.

import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_professional/features/sessions/session_labels.dart';
import 'package:friend_professional/features/shell/main_shell.dart';
import 'package:go_router/go_router.dart';
import 'package:friend_professional/features/sessions/sessions_screen.dart';

Map<String, dynamic> _appt(int id, String client, {required int cents, required String status}) => {
      'id': id,
      'client': {'id': id, 'name': client},
      'scheduled_at': DateTime.now().add(Duration(days: id)).toUtc().toIso8601String(),
      'duration_minutes': 45,
      'session_type': 'video',
      'kind': 'scheduled',
      'status': status,
      'price_cents': cents,
      'currency': 'ETB',
      'awaiting_professional': status == 'pending' && cents == 0,
      'join_state': status == 'pending' ? 'closed' : 'early',
      'confirmed_at': status == 'pending' ? null : DateTime.now().toIso8601String(),
    };

class _Server implements HttpClientAdapter {
  final calls = <String>[];
  final appts = [
    _appt(2, 'Hana', cents: 0, status: 'pending'),
    _appt(3, 'Dawit', cents: 50000, status: 'confirmed'),
  ];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    if (o.method != 'GET') {
      calls.add('${o.method} ${o.path}');
      final a = appts.firstWhere((a) => o.path.contains('/${a['id']}/'));
      final accept = o.path.endsWith('/accept');
      a.addAll({
        'status': accept ? 'confirmed' : 'cancelled',
        'awaiting_professional': false,
        'join_state': accept ? 'early' : 'closed',
        if (accept) 'confirmed_at': DateTime.now().toIso8601String(),
      });
    }
    return ResponseBody.fromString(jsonEncode({'data': appts}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<_Server> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = _Server();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
    await tester.pumpWidget(ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: const MaterialApp(home: SessionsScreen()),
    ));
    await tester.pumpAndSettle();
    return server;
  }

  testWidgets('only the free session asks for an answer, and accepting books it', (tester) async {
    final server = await open(tester);
    expect(find.text('Waiting for your answer'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('Cancel and refund'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(server.calls, ['POST /appointments/2/accept']);
    expect(find.text('Waiting for your answer'), findsNothing);
    expect(find.text('Hana'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('declining removes the request', (tester) async {
    final server = await open(tester);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(server.calls, ['POST /appointments/2/decline']);
    expect(find.text('Hana'), findsNothing);
  });

  testWidgets('a paid session is cancelled only after the refund is spelled out', (tester) async {
    final server = await open(tester);
    await tester.tap(find.text('Cancel and refund'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dawit paid 500 ETB'), findsOneWidget);
    expect(server.calls, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Cancel and refund'));
    // The empty list has a mascot that never stops moving: no pumpAndSettle.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Cancelled. 500 ETB was refunded.'), findsOneWidget);
    expect(server.calls, ['PUT /appointments/3/cancel']);
  });

  testWidgets('a booking made while the app is open shows up by itself', (tester) async {
    final server = await open(tester);
    server.appts.add(_appt(4, 'Selam', cents: 0, status: 'pending'));
    expect(find.text('Selam'), findsNothing);
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(find.text('Selam'), findsOneWidget);
    expect(find.text('Accept'), findsNWidgets(2));
  });

  testWidgets('every page says who wants to book, one tap from the answer', (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = _Server();
    final router = GoRouter(initialLocation: '/groups', routes: [
      StatefulShellRoute.indexedStack(builder: (_, _, shell) => MainShell(shell: shell), branches: [
        StatefulShellBranch(routes: [GoRoute(path: '/groups', builder: (_, _) => const Text('groups page'))]),
        StatefulShellBranch(routes: [GoRoute(path: '/sessions', builder: (_, _) => const SessionsScreen())]),
      ]),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Hana wants to book with you'), findsOneWidget);
    expect(find.descendant(of: find.byType(Badge), matching: find.text('1')), findsOneWidget);

    await tester.tap(find.text('Answer'));
    await tester.pumpAndSettle();
    expect(find.text('Hana wants to book with you'), findsNothing);
    expect(find.text('Accept'), findsOneWidget);
  });

  test('a request whose time has passed reads as not answered', () {
    final late = {..._appt(-1, 'Hana', cents: 0, status: 'pending')};
    expect(needsAnswer(late), isFalse);
    expect(isUpcomingSession(late), isFalse);
    expect(sessionStatus(late).$1, 'Not answered');
  });
}
