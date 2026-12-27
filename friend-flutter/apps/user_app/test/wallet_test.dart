import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_user/features/payments/wallet_screen.dart';

class _Server implements HttpClientAdapter {
  Object? sent;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    if (o.method == 'POST') {
      sent = o.data;
      return ResponseBody.fromString('{"message":"stop here"}', 503, headers: {
        'content-type': ['application/json'],
      });
    }
    return ResponseBody.fromString(
      jsonEncode(o.path.endsWith('transactions') ? {'data': []} : {'currency': 'ETB', 'balance_cents': 0, 'test_mode': true}),
      200,
      headers: {
        'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<_Server> open(WidgetTester tester, int? needed) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = _Server();
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = server;
    await tester.pumpWidget(ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: MaterialApp(home: WalletScreen(neededCents: needed)),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    return server;
  }

  testWidgets('a booking that is short asks for exactly what it needs', (tester) async {
    final server = await open(tester, 37550);
    await tester.tap(find.textContaining('375.50 ETB').last);
    await tester.pump(const Duration(seconds: 1));
    expect(server.sent, {'amount_cents': 37550});
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('any amount can be typed, within the limits', (tester) async {
    await open(tester, null);
    Future<void> type(String amount) async {
      await tester.tap(find.text('Other amount'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(TextField), amount);
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(seconds: 1));
    }

    await type('750');
    expect(find.textContaining('750 ETB'), findsWidgets);
    await type('0');
    expect(find.textContaining('Enter an amount from 1'), findsOneWidget);
    expect(find.textContaining('750 ETB'), findsWidgets);
  });
}
