import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../networking/api_client.dart';
import '../reminders/push_notices.dart';
import '../theme/design_tokens.dart';

/// Every conversation this person is in, kept current while the app is open:
/// on every notice, on coming back, and every 30 seconds in between.
class MessageInbox extends StateNotifier<AsyncValue<List<Map<String, dynamic>>>> {
  MessageInbox(this._dio) : super(const AsyncValue.loading()) {
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => load());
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
      final res = await _dio.get<Map<String, dynamic>>('/conversations', queryParameters: {'per_page': 50});
      if (!mounted) return;
      state = AsyncValue.data(((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>());
    } on DioException catch (e, s) {
      // Offline: keep what we know.
      if (mounted && !state.hasValue) state = AsyncValue.error(e, s);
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

final messageInboxProvider =
    StateNotifierProvider.autoDispose<MessageInbox, AsyncValue<List<Map<String, dynamic>>>>((ref) => MessageInbox(ref.watch(dioProvider)));

/// Messages this person has not read yet, over all conversations.
final unreadMessagesProvider = Provider.autoDispose<int>((ref) => [
      for (final c in ref.watch(messageInboxProvider).valueOrNull ?? const <Map<String, dynamic>>[])
        (c['unread_count'] as num?)?.toInt() ?? 0,
    ].fold(0, (a, b) => a + b));

/// Who a conversation is with: everybody in it but me.
String conversationName(Map<String, dynamic> conversation, int? me, {required String fallback}) {
  final title = conversation['title'] as String?;
  if (title != null && title.isNotEmpty) return title;
  final others = [
    for (final p in (conversation['participants'] as List? ?? const []).whereType<Map>())
      if ((p['id'] as num?)?.toInt() != me && '${p['name'] ?? ''}'.isNotEmpty) '${p['name']}',
  ];
  return others.isEmpty ? fallback : others.join(', ');
}

/// A new id for a message, so sending it again after a lost answer never
/// makes it arrive twice.
String newMessageId() => const Uuid().v4();

/// A red number, or an arrow when nothing waits. For rows that open a list.
class CountOrArrow extends StatelessWidget {
  const CountOrArrow(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => count > 0
      ? Badge(label: Text('$count'), largeSize: 24, padding: const EdgeInsets.symmetric(horizontal: 8))
      : const Icon(Icons.chevron_right_rounded, size: 28, color: FriendColors.borderStrong);
}
