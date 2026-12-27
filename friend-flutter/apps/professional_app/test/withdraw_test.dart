import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_professional/features/earnings/withdraw_sheet.dart';

/// Answers like the server and remembers what was sent.
class _Server implements HttpClientAdapter {
  _Server({this.account, this.drop = false});

  Map<String, dynamic>? account;
  final bool drop;
  final sent = <(String, Map)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    if (o.method != 'GET') sent.add((o.path, o.data as Map));
    if (drop && o.method == 'POST') {
      throw DioException.connectionError(requestOptions: o, reason: 'gone');
    }
    final Object reply = switch (o.method) {
      'GET' => {
          'account': account,
          'banks': [
            {'slug': 'telebirr', 'name': 'telebirr', 'type': 'mobile_money'},
            {'slug': 'cbe', 'name': 'Commercial Bank of Ethiopia', 'type': 'bank'},
          ],
        },
      'PUT' => {
          'account': {'bank_name': 'telebirr', 'account_name': 'Hana T', 'account_number': '•••• 4567'},
        },
      _ => {'status': 'succeeded', 'destination': 'telebirr •••• 4567'},
    };
    return ResponseBody.fromString(jsonEncode(reply), 200, headers: {
      'content-type': ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<List<Map<String, dynamic>?>> open(WidgetTester tester, _Server server) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dio = Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = server;
    final results = <Map<String, dynamic>?>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () async => results.add(await withdraw(c, dio, availableCents: 45050, currency: 'ETB')),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return results;
  }

  Future<void> tapButton(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  final saved = {'bank_name': 'telebirr', 'account_name': 'Hana T', 'account_number': '•••• 4567'};

  testWidgets('first withdrawal: add the account, then send everything', (tester) async {
    final server = _Server();
    final results = await open(tester, server);
    await tapButton(tester, 'Save');
    expect(find.text('Fill in every box.'), findsOneWidget);
    expect(server.sent, isEmpty);

    for (final (i, text) in ['0911234567', 'Hana T', 'secret'].indexed) {
      await tester.enterText(find.byType(TextField).at(i), text);
    }
    await tapButton(tester, 'Save');
    expect(server.sent.single.$2, {
      'bank_slug': 'telebirr', 'account_number': '0911234567', 'account_name': 'Hana T', 'password': 'secret',
    });

    expect(find.text('telebirr  •••• 4567'), findsOneWidget);
    await tapButton(tester, 'Withdraw now');
    expect(server.sent.last.$2, {'amount_cents': 45050});
    expect(results.single?['status'], 'succeeded');
  });

  testWidgets('refuses more than is available, without asking the server', (tester) async {
    final server = _Server(account: saved);
    await open(tester, server);
    await tester.enterText(find.byType(TextField), '451');
    await tapButton(tester, 'Withdraw now');
    expect(server.sent, isEmpty);
    expect(find.textContaining('Enter an amount from'), findsOneWidget);
  });

  testWidgets('a dropped connection closes the sheet instead of inviting a second try', (tester) async {
    final results = await open(tester, _Server(account: saved, drop: true));
    await tapButton(tester, 'Withdraw now');
    expect(results, [null]);
    expect(find.text('Withdraw now'), findsNothing);
    expect(find.textContaining('Check your payouts below'), findsOneWidget);
  });
}
