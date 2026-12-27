import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_user/l10n/tr.dart';

/// Asks how a finished session was. True once the rating is saved.
Future<bool> rateSession(BuildContext context, {required int appointmentId, required String name}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _RateSheet(appointmentId: appointmentId, name: name),
    ) ??
    false;

class _RateSheet extends ConsumerStatefulWidget {
  const _RateSheet({required this.appointmentId, required this.name});
  final int appointmentId;
  final String name;

  @override
  ConsumerState<_RateSheet> createState() => _RateSheetState();
}

class _RateSheetState extends ConsumerState<_RateSheet> {
  final _comment = TextEditingController();
  int _stars = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(dioProvider).post('/appointments/${widget.appointmentId}/reviews', data: {
        'rating': _stars,
        if (_comment.text.trim().isNotEmpty) 'comment': _comment.text.trim(),
        // Who someone talks to is private: reviews never carry a name.
        'is_anonymous': true,
      });
      if (mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = apiErrorMessage(e.response?.data, trx("Couldn't save it. Try again.", 'ማስቀመጥ አልተቻለም። እንደገና ይሞክሩ።'));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 4, 24, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(trx('How was your session?', 'ቆይታዎ እንዴት ነበር?'), style: theme.headlineMedium),
            const SizedBox(height: 6),
            Text(trx('With ${widget.name}. Your name is not shown.', 'ከ${widget.name} ጋር። ስምዎ አይታይም።'), style: theme.bodySmall),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    iconSize: 40,
                    isSelected: i <= _stars,
                    tooltip: trx('$i of 5', '$i ከ5'),
                    icon: const Icon(Icons.star_border_rounded, color: FriendColors.borderStrong),
                    selectedIcon: const Icon(Icons.star_rounded, color: FriendColors.pillarCooking),
                    onPressed: _busy ? null : () => setState(() => _stars = i),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _comment,
              minLines: 2,
              maxLines: 5,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: trx('Anything to add? (optional)', 'የሚጨምሩት ነገር አለ? (አማራጭ)'),
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: theme.bodySmall?.copyWith(color: FriendColors.error)),
              ),
            const SizedBox(height: 8),
            FriendGlowButton(
              label: trx('Send rating', 'ደረጃውን ላክ'),
              expanded: true,
              onPressed: _stars == 0 || _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
