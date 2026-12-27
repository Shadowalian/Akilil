// What a client sees while a free session waits for the professional.

import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_user/features/booking/appointments_screen.dart';

class _Server implements HttpClientAdapter {
  _Server(this.appts);
  final List<Map<String, dynamic>> appts;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async =>
      ResponseBody.fromString(jsonEncode({'data': appts}), 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  Map<String, dynamic> appt(int id, String pro, int days, Map<String, dynamic> extra) => {
        'id': id,
        'professional': {'id': id, 'name': pro},
        'scheduled_at': DateTime.now().add(Duration(days: days)).toUtc().toIso8601String(),
        'duration_minutes': 45,
        'price_cents': 0,
        'currency': 'ETB',
        'kind': 'scheduled',
        'join_state': 'closed',
        'awaiting_professional': false,
        ...extra,
      };

  testWidgets('waiting, declined, unanswered and refunded sessions read correctly', (tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))
      ..httpClientAdapter = _Server([
        appt(1, 'Sara', 3, {'status': 'pending', 'awaiting_professional': true}),
        appt(2, 'Abel', 4, {'status': 'cancelled', 'cancelled_by_professional': true}),
        appt(3, 'Meron', -2, {'status': 'pending', 'awaiting_professional': true}),
        appt(4, 'Yonas', 5, {
          'status': 'cancelled',
          'confirmed_at': DateTime.now().toIso8601String(),
          'cancelled_by_professional': true,
          'price_cents': 50000,
          'refunded_cents': 50000,
        }),
      ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: const MaterialApp(home: AppointmentsScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Waiting for Sara to accept. We will tell you.'), findsOneWidget);
    expect(find.text('Join session'), findsNothing);
    expect(find.textContaining('Declined'), findsOneWidget);
    expect(find.textContaining('Not answered'), findsOneWidget);
    expect(find.textContaining('Cancelled · 500 ETB refunded'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
