// What the first testers reported, so that it stays fixed.
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:friend_user/features/assessments/screenings.dart';
import 'package:friend_user/features/assessments/symptom_tracker_screen.dart';
import 'package:friend_user/features/booking/booking_screen.dart';
import 'package:friend_user/features/booking/rate_session.dart';
import 'package:friend_user/features/community/community_feed_screen.dart';
import 'package:friend_user/features/goals_habits/goals_habits_screen.dart';
import 'package:friend_user/features/journal/journal_editor_screen.dart';
import 'package:friend_user/features/journal/mood_analytics_screen.dart';
import 'package:friend_user/features/profile/my_details.dart';

class _Server implements HttpClientAdapter {
  _Server(this.answer);
  final (int, Object) Function(RequestOptions o) answer;
  final sent = <(String, Object?)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    if (o.method != 'GET') sent.add(('${o.method} ${o.path}', o.data));
    final (status, body) = answer(o);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Future<void> _open(WidgetTester tester, _Server server, Widget page, {double height = 5000}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = Size(420, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = server;
  await tester.pumpWidget(ProviderScope(
    overrides: [dioProvider.overrideWithValue(dio)],
    child: MaterialApp.router(
      routerConfig: GoRouter(initialLocation: '/page', routes: [
        GoRoute(path: '/page', builder: (_, _) => TabStage(child: page)),
        GoRoute(path: '/assessments/:type', builder: (_, s) => TabStage(child: ScreeningHistoryScreen(type: s.pathParameters['type']!))),
      ]),
    ),
  ));
  await _settle(tester);
}

/// The mascot never stops moving, so there is no "settled" to wait for.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  testWidgets('a goal at 0% can be moved, and the new value shows', (tester) async {
    var progress = 0;
    final server = _Server((o) {
      if (o.method == 'PUT') progress = (o.data as Map)['progress'] as int;
      final goal = {'id': 1, 'title': 'Sleep early', 'progress': progress, 'status': 'active'};
      return (200, {'data': o.method == 'GET' && o.path == '/goals' ? [goal] : o.method == 'GET' ? [] : goal});
    });
    await _open(tester, server, const GoalsHabitsScreen(), height: 1600);
    await tester.tap(find.text('Sleep early'));
    await _settle(tester);
    await tester.tap(find.textContaining('+25'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(progress, 25);
    expect(find.text('25%'), findsWidgets);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('both tests can be taken one after the other, and again', (tester) async {
    final kept = <Map<String, Object?>>[];
    final server = _Server((o) {
      if (o.method == 'POST' && o.path == '/screenings') {
        final d = o.data as Map;
        final score = (d['answers'] as List).fold<int>(0, (a, b) => a + (b as int));
        kept.insert(0, {
          'id': kept.length + 1, 'type': d['type'], 'score': score, 'max': d['type'] == 'gad7' ? 21 : 27,
          'severity': 'minimal', 'taken_at': '2026-12-27T10:00:00+00:00',
        });
        return (201, kept.first);
      }
      return (200, {'data': kept});
    });
    await _open(tester, server, const SymptomTrackerScreen());

    Future<void> take(String name, int questions) async {
      await tester.tap(find.text(name).last);
      await _settle(tester);
      for (var i = 0; i < questions; i++) {
        await tester.tap(find.text('Not at all (0)').at(i));
        await tester.pump();
      }
      await tester.tap(find.text('Save result'));
      await _settle(tester);
      await tester.tap(find.text('Done'));
      await _settle(tester);
    }

    await take('Anxiety', 7);
    await take('Depression', 9);
    await take('Anxiety', 7);
    expect(kept.map((k) => k['type']), ['gad7', 'phq9', 'gad7']);

    // The card on top opens every result of that test, with its date.
    await tester.tap(find.text('Anxiety').first);
    await _settle(tester);
    expect(find.textContaining('27 Dec 2026'), findsNWidgets(2));
  });

  testWidgets('after a self-harm answer the result speaks of help, not exercise', (tester) async {
    final server = _Server((o) => (o.method == 'POST' ? 201 : 200, {'data': []}));
    await _open(tester, server, const SymptomTrackerScreen());
    await tester.tap(find.text('Depression').last);
    await _settle(tester);
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.text('Not at all (0)').at(i));
      await tester.pump();
    }
    await tester.tap(find.text('Several days (1)').at(8));
    await _settle(tester);
    await tester.tap(find.text('Save result'));
    await _settle(tester);
    expect(find.textContaining('Our safety team has been told and will contact you. If'), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('Emergency numbers')), findsOneWidget);
  });

  testWidgets('a circle shows its own name', (tester) async {
    final server = _Server((o) => o.path.endsWith('/posts')
        ? (200, {'data': []})
        : (200, {'id': 4, 'name': 'Anxiety & stress', 'description': 'Talk it through'}));
    await _open(tester, server, const CommunityFeedScreen(channelId: '4'), height: 1200);
    expect(find.text('Anxiety & stress'), findsOneWidget);
    expect(find.text('Circle'), findsNothing);
  });

  testWidgets('mood trends draw any number of days', (tester) async {
    for (var days = 1; days <= 14; days++) {
      final server = _Server((_) => (200, {
            'group_by': 'day', 'avg': 3.2, 'streak': 2,
            'series': [
              for (var d = 1; d <= days; d++)
                {'bucket': '2026-12-${'$d'.padLeft(2, '0')}', 'date': '2026-12-${'$d'.padLeft(2, '0')}', 'avg_score': 3.0, 'avg': 3.0, 'samples': 1, 'count': 1},
            ],
          }));
      await _open(tester, server, const MoodAnalyticsScreen(), height: 1600);
      expect(tester.takeException(), isNull, reason: '$days days');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a journal entry that cannot be loaded is never opened empty', (tester) async {
    final server = _Server((_) => (500, {'message': 'Server Error'}));
    await _open(tester, server, const JournalEditorScreen(entryId: '7'), height: 1200);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('a finished session can be rated', (tester) async {
    final server = _Server((_) => (201, {'id': 1}));
    await _open(tester, server, Builder(builder: (c) => TextButton(
          onPressed: () => rateSession(c, appointmentId: 3, name: 'Dr. Selam'),
          child: const Text('rate'),
        )), height: 1000);
    await tester.tap(find.text('rate'));
    await _settle(tester);
    await tester.tap(find.byTooltip('4 of 5'));
    await tester.pump();
    await tester.tap(find.text('Send rating'));
    await _settle(tester);
    expect(server.sent.single.$1, 'POST /appointments/3/reviews');
    expect((server.sent.single.$2 as Map)['rating'], 4);
  });

  testWidgets('a missing date of birth is asked once and the booking goes on', (tester) async {
    var known = false;
    var booked = false;
    final server = _Server((o) {
      if (o.path == '/book') {
        booked = known;
        return known ? (201, {'id': 1}) : (422, {'message': 'x', 'code': 'date_of_birth_required'});
      }
      if (o.method != 'GET' && jsonEncode(o.data).contains('date_of_birth')) known = true;
      return (200, {'user': {'id': 1, 'name': 'Hana', 'email': 'h@x.test'}});
    });
    await _open(tester, server, Consumer(builder: (c, ref, _) => TextButton(
          onPressed: () => withBirthDate(c, () => ref.read(dioProvider).post('/book'), why: birthDateForMoney),
          child: const Text('book'),
        )), height: 1000);
    await tester.tap(find.text('book'));
    await _settle(tester);
    await tester.tap(find.text('Tap to choose'));
    await _settle(tester);
    await tester.tap(find.text('OK'));
    await _settle(tester);
    await tester.tap(find.text('Save and continue'));
    await _settle(tester);
    expect(known, isTrue);
    expect(booked, isTrue);
  });

  Map<String, Object?> pro() => {
        'id': 1, 'user_id': 9, 'display_name': 'Dr. Selam', 'session_duration_minutes': 45, 'hourly_rate_cents': 0,
        'care_formats': ['individual'], 'age_groups': ['adults'], 'category': {'name': 'Psychiatry', 'slug': 'psychiatry'},
      };

  testWidgets('booking opens on the first free day, or on the time that was tapped', (tester) async {
    final day = DateTime.now().add(const Duration(days: 3));
    DateTime at(int h) => DateTime(day.year, day.month, day.day, h);
    final server = _Server((o) => o.path.endsWith('available-slots')
        ? (200, {
            'slots': [],
            'days': [
              {'date': 'x', 'slots': [for (final h in [9, 14]) {'start_at': at(h).toUtc().toIso8601String(), 'duration_minutes': 45}]},
            ],
          })
        : (200, pro()));
    await _open(tester, server, const BookingScreen(proId: '1'), height: 1800);
    expect(find.text('9:00 AM'), findsOneWidget);
    expect(find.text('2:00 PM'), findsOneWidget);
    expect(find.textContaining('9:00 AM'), findsNWidgets(2)); // the chip and the summary

    await tester.pumpWidget(const SizedBox());
    await _open(tester, server, BookingScreen(proId: '1', at: at(14).toUtc().toIso8601String()), height: 1800);
    expect(find.textContaining('2:00 PM'), findsNWidgets(2));
  });

  testWidgets('open times that did not load are not called "no open times"', (tester) async {
    final server = _Server((o) => o.path.endsWith('available-slots') ? (500, {'message': 'x'}) : (200, pro()));
    await _open(tester, server, const BookingScreen(proId: '1'), height: 1800);
    expect(find.textContaining('No open times'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });
}
