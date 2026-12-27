import 'dart:io';
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:core/src/jitsi/call_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Set OUT to a folder to also save pictures of every state.
final _out = Platform.environment['OUT'];
final _shot = GlobalKey();

Map<String, dynamic> state({
  List<Map<String, dynamic>> people = const [],
  List<Map<String, dynamic>> messages = const [],
  bool joined = true,
  bool interrupted = false,
  bool mic = true,
  bool cam = true,
}) => {
  'joined': joined,
  'everJoined': true,
  'interrupted': interrupted,
  'micOn': mic,
  'camOn': cam,
  'quality': 80,
  'people': people,
  'messages': messages,
};

const sara = {'id': 'a', 'name': 'Dr. Sara Mekonnen Tadesse', 'muted': false};
Map<String, dynamic> msg(int i, {bool mine = false}) => {
  'id': 'm$i',
  'mine': mine,
  'name': 'Dr. Sara',
  'text': 'Message number $i, long enough to wrap on a small phone screen.',
  'at': 1798008270000 + i,
};

void main() {
  late void Function(List<dynamic>) page;
  var left = 0, ended = 0;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final dir = Directory('../../apps/user_app/assets/fonts');
    final nunito = FontLoader(friendFontFamily);
    for (final f in dir.listSync().whereType<File>().where((f) => f.path.contains('Nunito-') && f.path.endsWith('.ttf'))) {
      nunito.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await nunito.load();
    final icons = Platform.environment['ICONS'];
    if (icons != null) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(icons).readAsBytesSync())))).load();
    }
  });

  setUp(() {
    // Camera (1) and microphone (7): allowed.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => call.method == 'requestPermissions' ? {1: 1, 7: 1} : null,
    );
    left = ended = 0;
    JitsiSessionView.debugPage = (send) {
      page = send;
      return const ColoredBox(color: Color(0xFF35555C));
    };
  });
  tearDown(() => JitsiSessionView.debugPage = null);

  Future<void> open(WidgetTester t, Size size, double scale, {bool host = false}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 28, bottom: 20);
    t.view.viewPadding = const FakeViewPadding(top: 28, bottom: 20);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          theme: FriendAppTheme.light(),
          debugShowCheckedModeBanner: false,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            resizeToAvoidBottomInset: false,
            body: JitsiSessionView(
              roomUrl: 'https://meet.example/room',
              onLeave: () => left++,
              onEnd: host ? () => ended++ : null,
              onSos: host ? null : () {},
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
  }

  Future<void> say(WidgetTester t, Map<String, dynamic> s) async {
    page(['state', s]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> snap(WidgetTester t, String name) async {
    if (_out == null) return;
    await t.runAsync(() async {
      final image = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  /// Nothing you can press may sit on top of something else you can press.
  void noOverlaps(WidgetTester t) {
    final boxes = <Rect>[
      for (final e in find.byType(CallButton).hitTestable().evaluate()) t.getRect(find.byWidget(e.widget)),
      for (final e in find.byType(FriendSosChip).hitTestable().evaluate()) t.getRect(find.byWidget(e.widget)),
      for (final e in find.byType(IconButton).hitTestable().evaluate()) t.getRect(find.byWidget(e.widget)),
      for (final e in find.byKey(const ValueKey('call-messages')).evaluate()) t.getRect(find.byWidget(e.widget)),
    ];
    for (var i = 0; i < boxes.length; i++) {
      for (var j = i + 1; j < boxes.length; j++) {
        expect(boxes[i].deflate(.5).overlaps(boxes[j].deflate(.5)), isFalse, reason: '${boxes[i]} covers ${boxes[j]}');
      }
    }
  }

  for (final (name, size, scale) in [
    ('small', const Size(320, 568), 1.0),
    ('small-big-text', const Size(320, 568), 1.5),
    ('phone', const Size(390, 844), 1.0),
    ('landscape', const Size(740, 360), 1.0),
  ]) {
    testWidgets('call screen fits: $name', (t) async {
      await open(t, size, scale);
      await snap(t, '$name-1-connecting');
      await say(t, state());
      noOverlaps(t);
      await snap(t, '$name-2-waiting');
      await say(t, state(people: [sara]));
      noOverlaps(t);
      await snap(t, '$name-3-call');
      await say(
        t,
        state(
          people: [
            {...sara, 'muted': true},
          ],
          messages: [msg(1)],
          mic: false,
          interrupted: true,
        ),
      );
      noOverlaps(t);
      await snap(t, '$name-4-notices');

      // Chat: the call buttons go away while it is open.
      await t.tap(find.byIcon(Icons.chat_bubble_rounded).last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(CallButton).hitTestable(), findsNothing);
      expect(find.byType(FriendSosChip).hitTestable(), findsNothing);
      await say(
        t,
        state(
          people: [sara],
          messages: [for (var i = 1; i < 9; i++) msg(i, mine: i.isEven)],
        ),
      );
      noOverlaps(t);
      await snap(t, '$name-5-chat');
      t.view.viewInsets = FakeViewPadding(bottom: size.height * .4);
      await t.pump(const Duration(milliseconds: 100));
      await snap(t, '$name-6-keyboard');
      t.view.viewInsets = FakeViewPadding.zero;
      await t.pump();
      await t.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(CallButton).hitTestable(), findsNWidgets(6));

      await t.tap(find.byIcon(Icons.more_horiz_rounded));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await snap(t, '$name-7-more');
      await t.tapAt(const Offset(10, 5));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('controls hide during a call and come back with a tap', (t) async {
    await open(t, const Size(390, 844), 1);
    await say(t, state());
    await t.pump(const Duration(seconds: 10));
    expect(find.byType(CallButton).hitTestable(), findsNWidgets(6), reason: 'alone: keep them');
    await say(t, state(people: [sara]));
    await t.pump(const Duration(seconds: 7));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(CallButton).hitTestable(), findsNothing);
    page(['tap', {}]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(CallButton).hitTestable(), findsNWidgets(6));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('host can end for everyone or only step out', (t) async {
    await open(t, const Size(390, 844), 1, host: true);
    await say(t, state(people: [sara]));
    await t.tap(find.byIcon(Icons.call_end_rounded));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    await snap(t, 'host-end');
    await t.tap(find.text('End session'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect((left, ended), (0, 1));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('messages from before I came in are not announced', (t) async {
    await open(t, const Size(390, 844), 1);
    await say(t, state(people: [sara], messages: [msg(1)]));
    expect(find.text('1'), findsNothing);
    await say(t, state(people: [sara], messages: [msg(1), msg(2)]));
    expect(find.text('1'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  test('reminders: ten minutes before and at the start, only what is ahead', () {
    final now = DateTime.utc(2027, 1, 5, 9);
    UpcomingSession at(int id, Duration d) =>
        UpcomingSession(id: id, startsAt: now.add(d), opensAt: now, closesAt: now.add(const Duration(days: 1)));
    final plan = planReminders([
      at(7, const Duration(hours: 2)),
      at(3, const Duration(minutes: 5)),
      at(1, const Duration(minutes: -5)),
    ], now);
    expect(
      [for (final p in plan) (p.sessionId, p.starting, p.at.difference(now).inMinutes)],
      [(3, true, 5), (7, false, 110), (7, true, 120)],
    );
    expect({for (final p in plan) p.notificationId}.length, 3);
  });

  test('cancelled, finished and unaccepted sessions are never announced', () {
    Map<String, dynamic> a(String status, String join) => {
      'id': 1,
      'scheduled_at': '2027-01-05T09:00:00Z',
      'status': status,
      'join_state': join,
      'client': {'name': 'Hana'},
    };
    expect(UpcomingSession.fromApi(a('confirmed', 'early'), nameKey: 'client')?.withName, 'Hana');
    expect(UpcomingSession.fromApi(a('cancelled', 'closed'), nameKey: 'client'), isNull);
    expect(UpcomingSession.fromApi(a('in_progress', 'ended'), nameKey: 'client'), isNull);
  });
}
