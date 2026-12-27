// A new professional sees only their application until an admin approves it.

import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:friend_professional/features/auth/auth_controller.dart';
import 'package:friend_professional/features/onboarding/onboarding_screen.dart';

class _Server implements HttpClientAdapter {
  _Server(this.status, {this.papers = const []});
  String status;
  List<String> papers;
  Map<String, dynamic>? sent;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    if (o.path.endsWith('/submit')) {
      sent = Map<String, dynamic>.from(o.data as Map);
      status = 'in_review';
    }
    final open = status == 'pending' || status == 'rejected';
    return ResponseBody.fromString(
      jsonEncode({
        'application': {
          'status': status,
          'can_edit': open,
          'review_note': status == 'rejected' ? 'The degree is not readable.' : null,
        },
        'profile': {'category': {'slug': 'psychiatry'}, 'experience_years': 0},
        'documents': [
          for (final (i, p) in papers.indexed)
            {'id': i, 'document_type': p, 'original_filename': '$p.jpg', 'review_status': 'pending'},
        ],
      }),
      200,
      headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<void> open(WidgetTester tester, _Server server) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
    await tester.pumpWidget(ProviderScope(
      overrides: [dioProvider.overrideWithValue(dio)],
      child: const MaterialApp(home: OnboardingScreen()),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('an empty application is not sent', (tester) async {
    final server = _Server('pending');
    await open(tester, server);
    await press(tester, 'Send application');
    expect(server.sent, isNull);
    expect(find.text('This is still missing.'), findsNWidgets(2));
    expect(find.text('Enter the number of years, 1 or more.'), findsOneWidget);
  });

  testWidgets('a full application is sent, then they wait', (tester) async {
    final server = _Server('pending', papers: ['government_id', 'degree']);
    await open(tester, server);
    await tester.enterText(find.byKey(const ValueKey('years')), '6');
    await tester.enterText(find.byKey(const ValueKey('experience')), 'Six years at a hospital, then my own practice.');
    await tester.enterText(find.byKey(const ValueKey('about')), 'I help adults with worry, sleep and grief.');
    await tester.enterText(find.byKey(const ValueKey('phone')), '0911000000');
    await press(tester, 'Send application');
    expect(server.sent?['experience_years'], 6);
    expect(server.sent?['category'], 'psychiatry');
    expect(find.text('Application sent'), findsOneWidget);
    expect(find.text('Send application'), findsNothing);
  });

  testWidgets('a declined application shows why and can be sent again', (tester) async {
    await open(tester, _Server('rejected'));
    expect(find.text('Reason: The degree is not readable.'), findsOneWidget);
    expect(find.text('Send again'), findsOneWidget);
  });

  test('only professionals who are not approved have to apply', () {
    AuthUser user(String? s) => AuthUser.fromJson({'id': 1, 'role': 'professional', 'professional_status': s});
    for (final s in ['pending', 'in_review', 'rejected']) {
      expect(user(s).mustApply, isTrue);
    }
    for (final s in ['approved', 'revoked', null]) {
      expect(user(s).mustApply, isFalse);
    }
  });
}
