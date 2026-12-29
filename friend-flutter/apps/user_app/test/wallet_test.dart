import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_user/features/payments/wallet_screen.dart';

class _Server implements HttpClientAdapter {
  _Server({this.rate});
  final int? rate;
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
      jsonEncode(o.path.endsWith('transactions') ? {'data': []} : {'currency': 'ETB', 'balance_cents': 0, 'test_mode': true, 'card_birr_cents_per_usd': rate}),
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
  Future<_Server> open(WidgetTester tester, int? needed, {int? rate, double height = 640}) async {
    tester.view.physicalSize = Size(320, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = _Server(rate: rate);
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

  testWidgets('a card from abroad shows and pays the dollar price', (tester) async {
    final server = await open(tester, 100000, rate: 15000, height: 1400);
    await tester.tap(find.text('Visa or Mastercard, from abroad'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('wallet gets 1,000 ETB'), findsOneWidget);
    await tester.tap(find.text(r'Pay $6.67 by card'));
    await tester.pump(const Duration(seconds: 1));
    expect(server.sent, {'amount_cents': 100000, 'method': 'international_card'});
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('the card choice is hidden while it is not available', (tester) async {
    await open(tester, null, height: 1400);
    expect(find.textContaining('Mastercard'), findsNothing);
  });
}
