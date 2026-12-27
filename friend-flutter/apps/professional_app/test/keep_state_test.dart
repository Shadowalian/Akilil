// Moving between tabs keeps each page as it was and asks the server nothing.
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:friend_professional/features/post_session/post_session_notes_screen.dart';
import 'package:friend_professional/features/shell/main_shell.dart';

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

final _pageProvider = FutureProvider.autoDispose<String>((ref) async {
  ref.keepFresh();
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/page');
  return '${res.data?['text']}';
});

void main() {
  testWidgets('switching tabs keeps the text typed and sends no new request', (tester) async {
    final server = _Server((o) => (200, o.path == '/page' ? {'text': 'loaded'} : {'data': []}));
    Widget page(String name) => Consumer(
          builder: (_, ref, _) => Material(
            child: Column(children: [Text('$name ${ref.watch(_pageProvider).valueOrNull}'), const TextField()]),
          ),
        );
    await _open(tester, server, '/a', [
      StatefulShellRoute.indexedStack(builder: (_, _, shell) => MainShell(shell: shell), branches: [
        for (final n in ['a', 'b'])
          StatefulShellBranch(routes: [
            GoRoute(path: '/$n', builder: (_, _) => page(n), routes: [GoRoute(path: 'more', builder: (_, _) => Text('$n more'))]),
          ]),
      ]),
    ]);
    int asked() => server.calls.where((c) => c == 'GET /page').length;
    await tester.enterText(find.byType(TextField), 'half a thought');
    expect(asked(), 1);

    final shell = tester.widget<MainShell>(find.byType(MainShell)).shell;
    for (final i in [1, 0, 1, 0]) {
      shell.goBranch(i);
      await _settle(tester);
    }
    expect(find.text('half a thought'), findsOneWidget);
    expect(asked(), 1);
  });

  testWidgets('earlier notes stay above the form for a new one', (tester) async {
    final server = _Server((_) => (200, {
          'data': [
            {'id': 2, 'notes': 'Second note', 'created_at': '2026-12-26T10:00:00Z', 'action_items': ['walk']},
            {'id': 1, 'notes': 'First note', 'created_at': '2026-12-26T09:00:00Z'},
          ],
        }));
    await _open(tester, server, '/', [
      GoRoute(path: '/', builder: (_, _) => const PostSessionNotesScreen(appointmentId: '4')),
    ]);
    expect(tester.getTopLeft(find.text('First note')).dy, lessThan(tester.getTopLeft(find.text('Second note')).dy));
    expect(find.text('Plan: walk'), findsOneWidget);
    expect(find.text('Add to your notes'), findsOneWidget);
  });
}

/// The mascot never stops moving, so there is no "settled" to wait for.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}
