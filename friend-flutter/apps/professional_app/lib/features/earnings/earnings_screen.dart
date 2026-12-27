import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:core/core.dart';

import 'withdraw_sheet.dart';

/// Earnings: what is available to withdraw, where it came from, twelve
/// weeks of bookings as bars, payouts, and a payout request.
final _earningsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((
  ref,
) async {
  final dio = ref.read(dioProvider);
  final res = await dio.get<Map<String, dynamic>>(
    '/professional/earnings/summary',
    queryParameters: {
      'days': 84, // 12 weeks
    },
  );
  return res.data ?? const {};
});

final _payoutsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) async {
    final dio = ref.read(dioProvider);
    final res = await dio.get<Map<String, dynamic>>('/professional/payouts');
    return ((res.data?['data'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
  },
);

class EarningsScreen extends ConsumerWidget {
  const EarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earningsAsync = ref.watch(_earningsProvider);
    final payoutsAsync = ref.watch(_payoutsProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Earnings'))),
      body: RefreshIndicator(
        color: FriendColors.primary,
        backgroundColor: FriendColors.surface,
        onRefresh: () async {
          ref.invalidate(_earningsProvider);
          ref.invalidate(_payoutsProvider);
        },
        child: FriendContentWidth(
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(
              FriendLayout.horizontal,
              8,
              FriendLayout.horizontal,
              32,
            ),
            children: [
              earningsAsync.when(
                loading: () => const _LoadingCard(),
                error: (e, _) => CandyCard(
                  child: Row(
                    children: [
                      Expanded(child: Text(tr("Couldn't load earnings."), style: theme.textTheme.bodyMedium)),
                      TextButton(
                        onPressed: () {
                          ref.invalidate(_earningsProvider);
                          ref.invalidate(_payoutsProvider);
                        },
                        child: Text(tr('Try again')),
                      ),
                    ],
                  ),
                ),
                data: (data) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (data['test_mode'] == true) ...[
                      const TestModeBanner(),
                      const SizedBox(height: 12),
                    ],
                    _EarningsCard(data: data),
                  ],
                ),
              ),
              const SizedBox(height: FriendLayout.sectionGap),
              FriendSectionLabel(tr('Recent payouts')),
              payoutsAsync.when(
                loading: () => const SizedBox(height: 80),
                error: (e, _) => Text(
                  tr("Couldn't load payouts."),
                  style: theme.textTheme.bodySmall,
                ),
                data: (list) => list.isEmpty
                    ? CandyCard(
                        child: Text(
                          tr('No payouts yet.'),
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : FriendListGroup(
                        dividerIndent: 16,
                        children: [
                          for (final p in list) _PayoutTile(payout: p),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One tap to withdraw. The first time, it asks where to send the money.
class _WithdrawButton extends ConsumerStatefulWidget {
  const _WithdrawButton({required this.availableCents, required this.currency});

  final int availableCents;
  final String currency;

  @override
  ConsumerState<_WithdrawButton> createState() => _WithdrawButtonState();
}

class _WithdrawButtonState extends ConsumerState<_WithdrawButton> {
  bool _busy = false;

  Future<void> _open() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final payout = await withdraw(
        context,
        ref.read(dioProvider),
        availableCents: widget.availableCents,
        currency: widget.currency,
      );
      if (payout == null || !mounted) return;
      final to = payout['destination'] as String? ?? '';
      if (payout['status'] == 'succeeded') friendCelebrate(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            payout['status'] == 'succeeded'
                ? trx('Sent to $to', 'ወደ $to ተልኳል')
                : trx('On its way to $to', 'ወደ $to በመላክ ላይ ነው'),
          ),
        ),
      );
    } on DioException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e.response?.data, tr("Couldn't request a payout.")))),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        ref.invalidate(_payoutsProvider);
        ref.invalidate(_earningsProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: FriendColors.primary,
        disabledBackgroundColor: Colors.white.withValues(alpha: 0.4),
        disabledForegroundColor: Colors.white,
      ),
      onPressed: widget.availableCents >= minWithdrawalCents && !_busy ? _open : null,
      child: _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(trx('Withdraw', 'ገንዘብ ያውጡ')),
    ),
  );
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();
  @override
  Widget build(BuildContext context) => const CandyCard(
    child: SizedBox(
      height: 200,
      child: FriendLoader(),
    ),
  );
}

class _EarningsCard extends StatelessWidget {
  const _EarningsCard({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalCents = (data['total_cents'] as num? ?? 0).toInt();
    final available = (data['available_cents'] as num? ?? 0).toInt();
    final currency = data['currency'] as String? ?? 'ETB';
    final bySource = (data['by_source'] as Map?) ?? const {};
    final series = (data['series'] as List? ?? const [])
        .cast<Map<String, dynamic>>();

    // Twelve weekly totals, oldest first.
    final weeks = List<double>.filled(12, 0);
    for (var i = 0; i < series.length; i++) {
      final bucket = (i * 12 ~/ (series.isEmpty ? 1 : series.length)).clamp(
        0,
        11,
      );
      weeks[bucket] += ((series[i]['cents'] as num?)?.toDouble() ?? 0) / 100;
    }
    final maxWeek = weeks.fold<double>(0, (a, b) => b > a ? b : a);

    final sources = [
      (tr('Sessions'), Icons.videocam_rounded, FriendColors.aqua, bySource['sessions'] as num? ?? 0),
      (tr('Groups'), Icons.groups_2_rounded, FriendColors.lavender, bySource['groups'] as num? ?? 0),
      (tr('Gifts'), Icons.card_giftcard_rounded, FriendColors.live, bySource['gifts'] as num? ?? 0),
    ];
    final sourceTotal = sources.fold<num>(0, (a, s) => a + s.$4);
    Widget source((String, IconData, Color, num) s) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              FriendIconTile(icon: s.$2, color: s.$3, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(s.$1, style: theme.textTheme.titleSmall)),
                        Text(formatMoney(s.$4, currency), style: theme.textTheme.titleSmall?.copyWith(fontFeatures: friendTabular)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FriendProgressBar(value: sourceTotal > 0 ? s.$4 / sourceTotal : 0, color: s.$3, height: 12),
                  ],
                ),
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FriendGradientCard(
          gradient: FriendGradients.sunrise,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tr('Available to withdraw'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: FriendCountUp(
                  value: available.toDouble(),
                  format: (v) => formatMoney(v.round(), currency),
                  style: theme.textTheme.displaySmall?.copyWith(color: Colors.white, fontFeatures: friendTabular),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                tr('After the platform fee'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 18),
              _WithdrawButton(
                availableCents: available,
                currency: currency,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        CandyCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in sources) source(e),
              const Divider(height: 20, thickness: 2, color: FriendColors.border),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Booked, last 12 weeks'),
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  Text(
                    formatMoney(totalCents, currency),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontFeatures: friendTabular,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 140,
                child: maxWeek <= 0
                    ? Center(
                        child: Text(
                          tr('Nothing booked in this period yet.'),
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : BarChart(
                        BarChartData(
                          maxY: maxWeek * 1.15,
                          alignment: BarChartAlignment.spaceBetween,
                          barTouchData: BarTouchData(enabled: false),
                          titlesData: const FlTitlesData(show: false),
                          gridData: const FlGridData(show: false),
                          borderData: FlBorderData(show: false),
                          barGroups: [
                            for (var i = 0; i < 12; i++)
                              BarChartGroupData(
                                x: i,
                                barRods: [
                                  BarChartRodData(
                                    toY: weeks[i] <= 0
                                        ? maxWeek * 0.02
                                        : weeks[i],
                                    width: 18,
                                    color: weeks[i] <= 0
                                        ? FriendColors.recessed
                                        : (i == 11
                                              ? FriendColors.orange
                                              : FriendColors.aqua),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: Text(tr('12 weeks ago'), style: theme.textTheme.labelSmall)),
                  const SizedBox(width: 8),
                  Flexible(child: Text(tr('This week'), textAlign: TextAlign.end, style: theme.textTheme.labelSmall)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PayoutTile extends StatelessWidget {
  const _PayoutTile({required this.payout});
  final Map<String, dynamic> payout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cents = (payout['amount_cents'] as num? ?? 0).toInt();
    final currency = payout['currency'] as String? ?? 'ETB';
    final status = payout['status'] as String? ?? 'requested';
    final createdAt = DateTime.tryParse(payout['created_at'] as String? ?? '');
    final (label, color) = switch (status) {
      'sent' || 'succeeded' => (tr('Paid'), FriendColors.success),
      'failed' || 'cancelled' => (tr('Failed'), FriendColors.error),
      'approved' || 'processing' => (tr('Processing'), FriendColors.warning),
      _ => (tr('Requested'), FriendColors.textSecondary),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatMoney(cents, currency),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontFeatures: friendTabular,
                  ),
                ),
                if (createdAt != null)
                  Text(
                    trDate('d MMM y', createdAt.toLocal()),
                    style: theme.textTheme.bodySmall,
                  ),
                if (payout['destination'] is String)
                  Text(payout['destination'] as String, style: theme.textTheme.bodySmall),
                if (status == 'failed' && payout['failure_reason'] is String)
                  Text(
                    payout['failure_reason'] as String,
                    style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.error),
                  ),
              ],
            ),
          ),
          FriendStatusChip(label: label, color: color),
        ],
      ),
    );
  }
}
