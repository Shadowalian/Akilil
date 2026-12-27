import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';

import 'session_labels.dart';

/// A free session waiting for this professional's yes or no, on the
/// dashboard and in Sessions. Paid sessions never appear here.
class BookingRequestCard extends StatefulWidget {
  const BookingRequestCard({super.key, required this.appt, required this.onAnswer});

  final Map<String, dynamic> appt;
  final Future<void> Function(Map<String, dynamic> appt, bool accept) onAnswer;

  @override
  State<BookingRequestCard> createState() => _BookingRequestCardState();
}

class _BookingRequestCardState extends State<BookingRequestCard> {
  bool _busy = false;

  Future<void> _answer(bool accept) async {
    setState(() => _busy = true);
    await widget.onAnswer(widget.appt, accept);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appt = widget.appt;
    final walkIn = appt['kind'] == 'listening_request';
    final start = sessionStart(appt);
    final note = (appt['client_note'] as String?)?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CandyCard(
        tint: FriendColors.green,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text((appt['client'] as Map?)?['name'] as String? ?? tr('Client'), style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(
              walkIn || start == null ? trx('Wants to talk now', 'አሁን ማውራት ይፈልጋሉ') : sessionWhen(start),
              style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.primary, fontWeight: FontWeight.w800),
            ),
            Text('${sessionFormat(appt)} · ${sessionMedium(appt)} · ${trx('Free', 'ነጻ')}', style: theme.textTheme.bodySmall),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('“$note”', style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FriendGlowButton(
                    label: tr('Decline'),
                    secondary: true,
                    expanded: true,
                    onPressed: _busy ? null : () => _answer(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FriendGlowButton(
                    label: walkIn ? tr('Accept & join') : trx('Accept', 'ተቀበል'),
                    expanded: true,
                    onPressed: _busy ? null : () => _answer(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
