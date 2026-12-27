import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the strip and the pages agree when a session is accepted and ended', (tester) async {
    var now = <UpcomingSession>[];
    var listLoads = 0;
    final list = FutureProvider.autoDispose<int>((ref) async {
      ref.keepFresh();
      return ++listLoads;
    });
    final start = DateTime.now().toUtc();
    UpcomingSession session(String status) => UpcomingSession(
        id: 1, startsAt: start, opensAt: start.subtract(const Duration(minutes: 15)), closesAt: start.add(const Duration(hours: 1)),
        withName: 'Dr. Selam', status: status);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: SessionReminderHost(
          signedIn: true,
          inCall: () => false,
          load: () async => now,
          onJoin: (_) {},
          child: Consumer(builder: (_, ref, _) => Text('list ${ref.watch(list).valueOrNull}')),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Join now'), findsNothing);
    expect(listLoads, 1);

    // The professional accepts: the next look brings both up to date.
    now = [session('in_progress')];
    await tester.pump(const Duration(seconds: 31));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Join now'), findsOneWidget);
    expect(listLoads, 2);

    // Ended from this phone: gone at once, not a minute later.
    now = [];
    Freshness.instance.changed();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Join now'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
  });
}
