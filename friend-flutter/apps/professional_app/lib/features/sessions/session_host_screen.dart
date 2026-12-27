import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:core/core.dart';

/// Host session room — starts the appointment and opens the live Meet room.
class SessionHostScreen extends ConsumerStatefulWidget {
  const SessionHostScreen({super.key, required this.appointmentId});
  final String appointmentId;

  @override
  ConsumerState<SessionHostScreen> createState() => _SessionHostScreenState();
}

class _SessionHostScreenState extends ConsumerState<SessionHostScreen> {
  String? _roomUrl;
  String? _jwt;
  String? _displayName;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/appointments/${widget.appointmentId}/session/start',
      );
      final data = res.data ?? const {};
      final session = (data['session'] as Map<String, dynamic>?) ?? data;
      if (!mounted) return;
      setState(() {
        _roomUrl = (session['room_url'] as String?)?.trim();
        _jwt = session['token'] as String?;
        if (data['display_name'] is String &&
            (data['display_name'] as String).isNotEmpty) {
          _displayName = data['display_name'] as String;
        }
        _loading = false;
        final id = int.tryParse(widget.appointmentId);
        if (id != null) SessionReminders.instance.joined(id);
        if (_roomUrl == null || _roomUrl!.isEmpty) {
          _error = trx("Couldn't open the session room.", 'የቆይታውን ክፍል መክፈት አልተቻለም።');
        }
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(e.response?.data, trx("Couldn't open the session room.", 'የቆይታውን ክፍል መክፈት አልተቻለም።'));
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = trx("Couldn't open the session room.", 'የቆይታውን ክፍል መክፈት አልተቻለም።');
      });
    }
  }

  /// Finish for everyone: marks the session done and books the earnings, then
  /// on to the notes.
  Future<void> _end() async {
    final dio = ref.read(dioProvider);
    for (var attempt = 1; ; attempt++) {
      try {
        await dio.post<Map<String, dynamic>>('/appointments/${widget.appointmentId}/session/end');
        break;
      } on DioException catch (e) {
        if (!mounted) return;
        if (attempt < 3 && e.response == null) {
          await Future<void>.delayed(const Duration(seconds: 1));
          continue;
        }
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(apiErrorMessage(e.response?.data, trx("The session couldn't be marked as finished. Open it again and end it.", 'ቆይታው እንደተጠናቀቀ መመዝገብ አልተቻለም። እንደገና ከፍተው ይጨርሱት።'))),
        ));
        _leave();
        return;
      }
    }
    if (mounted) context.go('/sessions/${widget.appointmentId}/notes');
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/sessions');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: FriendDarkColors.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                strokeWidth: 2.5,
                color: FriendColors.primary,
              ),
              SizedBox(height: 16),
              Text(
                tr('Starting live session…'),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: FriendDarkColors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null || _roomUrl == null) {
      return Scaffold(
        backgroundColor: FriendDarkColors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _error ?? trx("Couldn't start the session.", 'ቆይታውን መጀመር አልተቻለም።'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: FriendDarkColors.textSecondary),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _start();
                }, child: Text(tr('Retry'))),
                TextButton(onPressed: _leave, child: Text(tr('Back'))),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: FriendDarkColors.background,
      // The chat inside the call makes room for the keyboard itself.
      resizeToAvoidBottomInset: false,
      body: JitsiSessionView(
        roomUrl: _roomUrl!,
        jwt: _jwt,
        displayName: _displayName,
        onLeave: _leave,
        onEnd: _end,
        isHost: true,
      ),
    );
  }
}
