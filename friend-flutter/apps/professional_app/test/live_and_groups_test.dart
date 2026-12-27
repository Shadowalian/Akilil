// Going live and running a group: every button does something or says why not.
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:friend_professional/features/groups/groups_screen.dart';
import 'package:friend_professional/features/studio/studio_screens.dart';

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
  List<RouteBase> live() => [
        GoRoute(path: '/live', builder: (_, _) => const LiveStudioScreen()),
        GoRoute(path: '/live/:id/host', builder: (_, s) => Text('on air ${s.pathParameters['id']}')),
      ];

  testWidgets('go live now: asks for a title, then goes on air', (tester) async {
    final server = _Server((o) => switch ('${o.method} ${o.path}') {
          'POST /live-streams' => (201, {'stream': {'id': 9}}),
          'GET /live-streams' => (200, {'data': []}),
          _ => (200, {'can_go_live': true, 'is_chef': false}),
        });
    await _open(tester, server, '/live', live());
    await tester.tap(find.text('New broadcast'));
    await _settle(tester);

    await tester.tap(find.text('Go live now'));
    await _settle(tester);
    expect(find.textContaining('Write a title first'), findsOneWidget);
    expect(server.calls, isNot(contains('POST /live-streams')));

    await tester.enterText(find.byType(TextField), 'Evening prayer');
    await tester.tap(find.text('Go live now'));
    await _settle(tester);
    expect(server.sent, {'title': 'Evening prayer'});
    expect(find.text('on air 9'), findsOneWidget);
  });

  testWidgets('a refused broadcast says why and keeps the form', (tester) async {
    final server = _Server((o) => switch ('${o.method} ${o.path}') {
          'POST /live-streams' => (422, {'message': 'You are already live. End that broadcast first.'}),
          'GET /live-streams' => (200, {'data': [{'id': 3, 'title': 'Old one', 'status': 'live'}]}),
          _ => (200, {'can_go_live': true, 'is_chef': false}),
        });
    await _open(tester, server, '/live', live());
    await tester.tap(find.text('New broadcast'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'Evening prayer');
    await tester.tap(find.text('Go live now'));
    await _settle(tester);
    expect(find.text('You are already live. End that broadcast first.'), findsOneWidget);
    expect(find.text('Evening prayer'), findsOneWidget);
  });

  testWidgets('a broadcast left on air can be ended from the list', (tester) async {
    final server = _Server((o) => o.path == '/live-streams'
        ? (200, {'data': [{'id': 3, 'title': 'Old one', 'status': 'live'}]})
        : (200, {'can_go_live': true, 'is_chef': false}));
    await _open(tester, server, '/live', live());
    await tester.tap(find.text('End broadcast'));
    await _settle(tester);
    await tester.tap(find.text('End'));
    await _settle(tester);
    expect(server.calls, contains('POST /live-streams/3/end'));
  });

  List<RouteBase> groups() => [
        GoRoute(path: '/groups', builder: (_, _) => const GroupsScreen()),
        GoRoute(path: '/groups/:id', builder: (_, s) => GroupDetailScreen(groupId: s.pathParameters['id']!)),
        GoRoute(path: '/groups/meetings/:id/host', builder: (_, s) => Text('hosting ${s.pathParameters['id']}')),
      ];
  (int, Object) group(RequestOptions o, {String meeting = 'live'}) => switch ('${o.method} ${o.path}') {
        'POST /therapy-groups' => (201, {'group': {'id': 5}}),
        'POST /therapy-groups/5/meetings' => (201, {'meeting': {'id': 8}}),
        'GET /therapy-groups' => (200, {'data': []}),
        'GET /therapy-groups/5' => (200, {'group': {'id': 5, 'title': 'Grief', 'is_open': false}}),
        'GET /therapy-groups/5/meetings' => (200, {
            'data': [{'id': 7, 'title': 'Grief', 'status': meeting, 'scheduled_at': '2026-12-12T10:00:00Z'}],
          }),
        'GET /therapy-groups/5/members' || 'POST /therapy-groups/5/members' => (200, {
            'data': [if (o.method == 'POST') {'user_id': 2, 'name': 'Hana', 'status': 'invited'}],
            'can_invite': [if (o.method == 'GET') {'user_id': 2, 'name': 'Hana'}],
          }),
        _ => (200, <String, dynamic>{}),
      };

  testWidgets('a new group is private, and clients are invited to it', (tester) async {
    final server = _Server(group);
    await _open(tester, server, '/groups', groups());
    await tester.tap(find.text('New group'));
    await _settle(tester);
    await tester.tap(find.text('Create'));
    await _settle(tester);
    expect(find.text('Give the group a name first.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Grief');
    await tester.tap(find.text('Create'));
    await _settle(tester);
    expect(server.sent, {'title': 'Grief', 'is_open': false});

    await tester.tap(find.text('Invite a client'));
    await _settle(tester);
    await tester.tap(find.text('Hana'));
    await _settle(tester);
    expect(server.sent, {'user_id': 2});
    expect(find.text('Invited, no answer yet'), findsOneWidget);
  });

  testWidgets('a group call left live is closed from the group page', (tester) async {
    final server = _Server(group);
    await _open(tester, server, '/groups/5', groups());
    await tester.tap(find.text('End call'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'End call'));
    await _settle(tester);
    expect(server.calls, contains('POST /therapy-group-meetings/7/end'));
  });

  testWidgets('start now opens the call in one tap', (tester) async {
    final server = _Server((o) => group(o, meeting: 'ended'));
    await _open(tester, server, '/groups/5', groups());
    await tester.tap(find.text('Start now'));
    await _settle(tester);
    expect(find.text('hosting 8'), findsOneWidget);
  });
}

/// The mascot never stops moving, so there is no "settled" to wait for.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}
