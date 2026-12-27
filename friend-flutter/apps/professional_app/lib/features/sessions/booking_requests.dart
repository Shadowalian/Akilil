import 'dart:async';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_professional/l10n/tr.dart';

import 'session_labels.dart';

/// Bookings waiting for this professional's yes or no, kept fresh while the
/// app is open: every 20 seconds, on every notice, and on coming back.
/// Null until the first answer from the server.
class BookingRequests extends StateNotifier<List<Map<String, dynamic>>?> {
  BookingRequests(this._dio) : super(null) {
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => load());
    _life = AppLifecycleListener(onResume: load);
    PushNotices.instance.arrived.addListener(load);
    load();
  }

  final Dio _dio;
  late final Timer _timer;
  late final AppLifecycleListener _life;

  Future<void> load() async {
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    try {
      final res = await _dio.get<Map<String, dynamic>>('/professional/appointments', queryParameters: {'status': 'pending', 'per_page': 100});
      if (!mounted) return;
      state = (res.data?['data'] as List? ?? const []).cast<Map<String, dynamic>>().where(needsAnswer).toList()
        ..sort((a, b) => '${a['scheduled_at']}'.compareTo('${b['scheduled_at']}'));
    } on DioException catch (_) {
      // Offline: keep what we know.
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _life.dispose();
    PushNotices.instance.arrived.removeListener(load);
    super.dispose();
  }
}

final bookingRequestsProvider =
    StateNotifierProvider.autoDispose<BookingRequests, List<Map<String, dynamic>>?>((ref) => BookingRequests(ref.watch(dioProvider)));

/// Runs [refresh] when a request came in or was answered elsewhere.
void refreshOnBookingRequests(WidgetRef ref, VoidCallback refresh) {
  ref.listen(
    bookingRequestsProvider.select((list) => list?.map((a) => a['id']).join(',')),
    (before, now) {
      if (before != null && before != now) refresh();
    },
  );
}

/// "Hana wants to book with you", above every page until it is answered.
class BookingRequestStrip extends StatelessWidget {
  const BookingRequestStrip({super.key, required this.requests, required this.onOpen});

  final List<Map<String, dynamic>> requests;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final first = requests.first;
    final name = (first['client'] as Map?)?['name'] as String? ?? tr('Client');
    final walkIn = first['kind'] == 'listening_request';
    final start = sessionStart(first);
    final more = requests.length - 1;
    final title = walkIn
        ? trx('$name wants to talk now', '$name አሁን ማውራት ይፈልጋሉ')
        : trx('$name wants to book with you', '$name ከእርስዎ ጋር ቀጠሮ መያዝ ይፈልጋሉ');
    final detail = [
      if (!walkIn && start != null) sessionWhen(start),
      if (more > 0) trx('and $more more', 'እና ሌሎች $more'),
    ].join(' · ');
    return Material(
      color: FriendColors.primary,
      child: InkWell(
        onTap: onOpen,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(children: [
              const Icon(Icons.event_available_rounded, color: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: friendFont(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14, height: 1.2)),
                  if (detail.isNotEmpty)
                    Text(detail, style: friendFont(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13, height: 1.3)),
                ]),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onOpen,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: FriendColors.primary,
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Text(trx('Answer', 'መልስ ይስጡ')),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
