// The client side of groups, and of a session the professional has closed.
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:friend_user/features/groups/groups_screen.dart';
import 'package:friend_user/features/session_room/session_room_screen.dart';

class _Server implements HttpClientAdapter {
  _Server(this.answer);
  final (int, Object) Function(RequestOptions o) answer;
  final calls = <String>[];
  Map? sent;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    calls.add('${o.method} ${o.path}');
    if (o.method != 'GET') sent = o.data is Map ? o.data as Map : null;
    final (status, body) = answer(o);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _open(WidgetTester tester, _Server server, String at, List<RouteBase> routes) async {
  tester.view.physicalSize = const Size(420, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
  await tester.pumpWidget(ProviderScope(
    overrides: [dioProvider.overrideWithValue(dio)],
    child: MaterialApp.router(routerConfig: GoRouter(initialLocation: at, routes: routes)),
  ));
  await _settle(tester);
}

void main() {
  testWidgets('a session the professional finished says so and offers a message', (tester) async {
    final server = _Server((o) => o.method == 'GET'
        ? (200, {'id': 4, 'status': 'completed', 'professional_user_id': 12, 'professional': {'name': 'Dr. Selam'}})
        : (422, {'message': 'This session is over.'}));
    await _open(tester, server, '/room', [
      GoRoute(path: '/room', builder: (_, _) => const SessionRoomScreen(appointmentId: '4')),
    ]);
    expect(find.text('Your session has ended'), findsOneWidget);
    expect(find.textContaining('Dr. Selam'), findsOneWidget);
    expect(find.text('Send a message'), findsOneWidget);
  });

  List<RouteBase> routes() => [
        GoRoute(path: '/groups', builder: (_, _) => const TabStage(child: ClientGroupsScreen())),
        GoRoute(path: '/family', builder: (_, _) => const Text('family page')),
      ];
  final invited = {
    'data': [
      {'id': 5, 'title': 'Grief', 'member_count': 2, 'is_member': false, 'is_invited': true},
    ],
  };

  testWidgets('an invited client can decline', (tester) async {
    final server = _Server((_) => (200, invited));
    await _open(tester, server, '/groups', routes());
    expect(find.text('You are invited'), findsOneWidget);
    await tester.tap(find.text('Decline'));
    await _settle(tester);
    expect(server.calls, contains('POST /therapy-groups/5/leave'));
  });

  testWidgets('joining without a date of birth asks for it right there', (tester) async {
    final server = _Server((o) => o.method == 'POST'
        ? (422, {'message': 'Please add your date of birth to continue.', 'code': 'date_of_birth_required'})
        : (200, invited));
    await _open(tester, server, '/groups', routes());
    await tester.tap(find.text('Join'));
    await _settle(tester);
    expect(find.text('When were you born?'), findsOneWidget);
    expect(find.text('family page'), findsNothing);
    expect(server.calls, contains('POST /therapy-groups/5/join'));
  });
}

/// The mascot never stops moving, so there is no "settled" to wait for.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}
