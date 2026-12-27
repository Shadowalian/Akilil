// Chat speaks the server's language: it sends "content", reads
// "content_encrypted", and polling never repeats a message.

import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_professional/features/auth/auth_controller.dart';
import 'package:friend_professional/features/messaging/conversation_screen.dart';

class _Server implements HttpClientAdapter {
  final messages = <Map<String, dynamic>>[
    {'id': 1, 'content_encrypted': 'Hello there', 'sender': {'id': 2, 'name': 'Bethlehem'}},
  ];
  Map? sent;
  final ids = <Object?>[];
  bool refuse = false;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    ResponseBody json(Object body, int status) => ResponseBody.fromString(jsonEncode(body), status, headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
    if (o.method == 'POST') {
      sent = o.data as Map;
      ids.add(sent!['client_uuid']);
      if (refuse) return json({'message': 'You can no longer write here.'}, 422);
      if (sent!['content'] == null) return json({'message': 'The content field is required.'}, 422);
      messages.insert(0, {'id': 2, 'content_encrypted': sent!['content'], 'sender': {'id': 7, 'name': 'Me'}});
      return json(messages.first, 201);
    }
    return json({'data': messages}, 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('a message is sent, shown once, and stays once after polling', (tester) async {
    final server = _Server();
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        currentUserProvider.overrideWithValue(
          const AuthUser(id: 7, name: 'Me', email: 'me@example.com', role: 'user', totpEnabled: false, totpConfirmed: false),
        ),
      ],
      child: const MaterialApp(home: ConversationScreen(conversationId: '1')),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Hello there'), findsOneWidget);
    expect(find.text('Bethlehem'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'See you at 3');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(server.sent!['content'], 'See you at 3');
    expect(find.text('See you at 3'), findsOneWidget);

    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Hello there'), findsOneWidget);
    expect(find.text('See you at 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a refused message says why, and trying again keeps its id', (tester) async {
    final server = _Server()..refuse = true;
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dioProvider.overrideWithValue(dio),
        currentUserProvider.overrideWithValue(
          const AuthUser(id: 7, name: 'Me', email: 'me@example.com', role: 'user', totpEnabled: false, totpConfirmed: false),
        ),
      ],
      child: const MaterialApp(home: ConversationScreen(conversationId: '1')),
    ));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(find.byType(TextField), 'See you at 3');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('You can no longer write here.'), findsOneWidget);
    server.refuse = false;
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(server.ids, hasLength(2));
    expect(server.ids.toSet(), hasLength(1));
    expect('${server.ids.first}', matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
