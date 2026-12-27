import 'package:friend_user/l10n/tr.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../../router.dart';
import '../messaging/conversations_screen.dart';

/// Client session room — straight into the call.
class SessionRoomScreen extends ConsumerStatefulWidget {
  const SessionRoomScreen({super.key, required this.appointmentId});
  final String appointmentId;

  @override
  ConsumerState<SessionRoomScreen> createState() => _SessionRoomScreenState();
}

class _SessionRoomScreenState extends ConsumerState<SessionRoomScreen> {
  bool _loading = true;
  String? _roomUrl;
  String? _jwt;
  String? _displayName;
  String? _error;
  int? _recipeId;

  /// The professional finished the session.
  bool _ended = false;
  int? _proUserId;
  String? _proName;

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  Future<bool> _isOver() async {
    final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/appointments/${widget.appointmentId}');
    final a = (res.data?['data'] as Map<String, dynamic>?) ?? res.data ?? const {};
    _proUserId = (a['professional_user_id'] as num?)?.toInt();
    _proName = (a['professional'] as Map?)?['name'] as String?;
    return const {'completed', 'cancelled'}.contains(a['status']);
  }

  Future<void> _showEnded() async {
    setState(() => _ended = true);
    // Whom to offer a message to.
    if (_proUserId == null) await _isOver().catchError((_) => true);
    if (mounted) setState(() {});
  }

  Future<void> _initSession() async {
    final dio = ref.read(dioProvider);
    try {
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
      final body = e.response?.data;
      if (e.response?.statusCode == 422 && await _isOver().catchError((_) => false)) {
        if (mounted) setState(() => _ended = true);
        return;
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(body, trx("Couldn't open the session room.", 'የቆይታውን ክፍል መክፈት አልተቻለም።'));
        if (body is Map && body['code'] == 'ingredients_required') {
          _recipeId = (body['recipe_id'] as num?)?.toInt();
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = trx("Couldn't open the session room.", 'የቆይታውን ክፍል መክፈት አልተቻለም።');
      });
    }
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/appointments');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ended) {
      final name = _proName;
      return Scaffold(
        backgroundColor: FriendColors.background,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(FriendLayout.horizontal),
            child: Column(
              children: [
                FriendEmptyState(
                  icon: Icons.task_alt_rounded,
                  title: trx('Your session has ended', 'ቆይታዎ አብቅቷል'),
                  message: name == null
                      ? trx('Thank you for being here.', 'ስለመጡ እናመሰግናለን።')
                      : trx('$name closed the session. Thank you for being here.', '$name ቆይታውን ዘግተዋል። ስለመጡ እናመሰግናለን።'),
                  ctaLabel: trx('Done', 'ጨርስ'),
                  onCta: _leave,
                ),
                if (_proUserId != null)
                  FriendGlowButton(
                    label: trx('Send a message', 'መልእክት ይላኩ'),
                    icon: Icons.chat_bubble_outline_rounded,
                    secondary: true,
                    onPressed: () => openConversationWith(context, ref, _proUserId!),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (_loading) {
      return SessionConnectingView(
        message: tr('Getting your room ready…'),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: FriendColors.background,
        appBar: AppBar(leading: BackButton(onPressed: _leave)),
        body: FriendEmptyState(
          icon: _recipeId != null ? Icons.shopping_basket_outlined : Icons.videocam_off_outlined,
          title: _recipeId != null ? tr('Ingredients first') : tr("Can't join yet"),
          message: _error,
          ctaLabel: _recipeId != null ? 'Open shopping list' : tr('Try again'),
          onCta: () async {
            if (_recipeId != null) {
              await context.push('/recipes/$_recipeId?appointment=${widget.appointmentId}');
            }
            if (!mounted) return;
            setState(() {
              _error = null;
              _recipeId = null;
              _loading = true;
            });
            _initSession();
          },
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
        onEnded: _showEnded,
        isOver: _isOver,
        onSos: () => context.push(AppRoutes.crisis),
      ),
    );
  }
}
