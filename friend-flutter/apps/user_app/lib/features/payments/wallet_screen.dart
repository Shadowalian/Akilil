import 'dart:math' as math;

import 'package:friend_user/l10n/tr.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:core/core.dart';

import '../../l10n/app_locale.dart';
import '../../router.dart';
import '../profile/my_details.dart';

final _walletProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final res = await ref.read(dioProvider).get<Map<String, dynamic>>('/me/wallet');
  return res.data ?? const <String, dynamic>{};
});

final _transactionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final res =
      await ref.read(dioProvider).get<Map<String, dynamic>>('/me/wallet/transactions');
  return ((res.data?['data'] as List?) ?? const []).cast<Map<String, dynamic>>();
});

/// C11 Wallet — balance hero, top-up, activity ledger.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key, this.neededCents});

  /// How much more the booking that sent the person here needs. Picks a
  /// large enough amount, and returns to the booking once it is paid.
  final int? neededCents;

  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  /// What will be paid: exactly what the booking needs, or a usual amount.
  late int _topupCents = widget.neededCents == null ? 100000 : math.max(widget.neededCents!, 100);
  bool _busy = false;

  /// Paying with a Visa or Mastercard from abroad, charged in US dollars.
  bool _abroad = false;

  static const _presets = [50000, 100000, 200000, 500000];

  /// The server takes 1 to 100,000 ETB at a time.
  static const _maxCents = 10000000;

  static String _etb(int cents) =>
      '${NumberFormat(cents % 100 == 0 ? '#,###' : '#,##0.00').format(cents / 100)} ETB';

  /// What a card is charged, rounded up to the cent just as the server does.
  static String _usd(int cents, int rate) => NumberFormat.simpleCurrency(name: 'USD').format((cents * 100 / rate).ceil() / 100);

  Future<void> _pickAmount() async {
    final ctrl = TextEditingController();
    final cents = await showDialog<int>(
      context: context,
      builder: (c) {
        void done() {
          final value = ((double.tryParse(ctrl.text.trim().replaceAll(',', '')) ?? 0) * 100).round();
          Navigator.pop(c, value);
        }

        return AlertDialog(
          title: Text(trx('How much?', 'ስንት ብር?')),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(suffixText: 'ETB'),
            onSubmitted: (_) => done(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: done,
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
    if (cents == null || !mounted) return;
    if (cents < 100 || cents > _maxCents) {
      _say(trx('Enter an amount from 1 to 100,000 ETB.', 'ከ1 እስከ 100,000 ብር ያስገቡ።'));
      return;
    }
    setState(() => _topupCents = cents);
  }

  /// Birr cents per US dollar, or null while foreign cards cannot be used.
  int? get _cardRate => (ref.read(_walletProvider).valueOrNull?['card_birr_cents_per_usd'] as num?)?.toInt();

  void _refresh() {
    ref.invalidate(_walletProvider);
    ref.invalidate(_transactionsProvider);
  }

  void _say(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// The server asks the payment provider. Right after paying, the answer
  /// can take a few seconds, so ask again for a while.
  Future<String> _verify(String reference, {required bool returned}) async {
    for (var attempt = 0; ; attempt++) {
      final res = await ref.read(dioProvider).post<Map<String, dynamic>>('/wallet/topup/$reference/verify');
      final status = res.data?['status'] as String? ?? 'pending';
      if (status != 'pending' || !returned || attempt == 5) return status;
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted) return status;
    }
  }

  Future<void> _topUp() async {
    if (_busy) return;
    final abroad = _abroad && _cardRate != null;
    setState(() => _busy = true);
    try {
      final res = await withBirthDate(
        context,
        () => ref.read(dioProvider).post<Map<String, dynamic>>('/wallet/topup', data: {
              'amount_cents': _topupCents,
              if (abroad) 'method': 'international_card',
            }),
        why: birthDateForMoney,
      );
      if (!mounted) return;
      final data = res.data ?? const {};
      final reference = data['reference'] as String;

      final returned = await Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => CheckoutScreen(
            url: Uri.parse(data['checkout_url'] as String),
            returnUrl: Uri.parse(data['return_url'] as String),
            testMode: data['test_mode'] == true,
          ),
        ),
      );
      if (!mounted) return;

      final status = await _verify(reference, returned: returned == true);
      if (!mounted) return;
      _refresh();
      switch (status) {
        case 'succeeded':
          _say(tr('Payment received. Your wallet is topped up.'));
          if (widget.neededCents != null && context.canPop()) context.pop(true);
        case 'failed':
          _say(tr('The payment did not go through. Your wallet was not changed.'));
        default:
          _say(returned == true
              ? tr('Your payment is still being checked. Your wallet updates as soon as it is confirmed.')
              : tr('Payment not finished. Your wallet was not changed.'));
      }
    } on DioException catch (e) {
      if (!mounted) return;
      _refresh();
      _say(apiErrorMessage(e.response?.data, tr('Network error — check connection and try again.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatBalance(int cents, String currency, S s) {
    final major = (cents / 100).round();
    final formatted = NumberFormat('#,###').format(major);
    if (currency == 'ETB') return formatted;
    return NumberFormat.simpleCurrency(name: currency).format(cents / 100);
  }

  String _formatTxAmount(int cents, String currency, S s, {required bool credit}) {
    final major = (cents / 100).abs();
    final formatted = NumberFormat('#,###.00').format(major);
    final prefix = credit ? '+' : '−';
    if (currency == 'ETB') return '$prefix$formatted';
    return '$prefix${NumberFormat.simpleCurrency(name: currency).format(major)}';
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(_walletProvider);
    final transactions = ref.watch(_transactionsProvider);
    final s = ref.watch(stringsProvider);
    final rate = _cardRate;
    final abroad = _abroad && rate != null;
    final presetLabel = abroad
        ? trx('Pay ${_usd(_topupCents, rate)} by card', 'በካርድ ${_usd(_topupCents, rate)} ይክፈሉ')
        : s.topUpAmount(_etb(_topupCents));

    return Scaffold(
      backgroundColor: FriendColors.background,
      appBar: AppBar(
        backgroundColor: FriendColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, size: 24),
          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.profile),
        ),
      ),
      body: RefreshIndicator(
        color: FriendColors.primary,
        onRefresh: () async => _refresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            FriendLayout.horizontal,
            0,
            FriendLayout.horizontal,
            120,
          ),
          children: [
            Text(
              s.wallet,
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(color: FriendColors.textPrimary),
            ),
            const SizedBox(height: 20),
            if (wallet.valueOrNull?['test_mode'] == true) ...[
              const TestModeBanner(),
              const SizedBox(height: 14),
            ],
            wallet.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (error, stackTrace) => Text(
                s.walletLoadError,
                style: const TextStyle(fontFamily: friendFontFamily),
              ),
              data: (w) {
                final currency = w['currency'] as String? ?? 'ETB';
                final cents = (w['balance_cents'] as num?)?.toInt() ?? 0;
                return _BalanceHero(
                  amount: _formatBalance(cents, currency, s),
                  currency: currency,
                  label: s.availableBalance,
                );
              },
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cents in {
                  if (widget.neededCents != null) math.max(widget.neededCents!, 100),
                  ..._presets,
                  _topupCents,
                })
                  _AmountChip(
                    label: _etb(cents),
                    selected: _topupCents == cents,
                    onTap: () => setState(() => _topupCents = cents),
                  ),
                _AmountChip(
                  label: trx('Other amount', 'ሌላ መጠን'),
                  selected: false,
                  onTap: _pickAmount,
                ),
              ],
            ),
            if (rate != null) ...[
              const SizedBox(height: 22),
              Text(
                trx('How do you want to pay?', 'እንዴት መክፈል ይፈልጋሉ?'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: FriendColors.textPrimary),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _AmountChip(
                    label: trx('In birr, from Ethiopia', 'በብር፣ ከኢትዮጵያ'),
                    selected: !abroad,
                    onTap: () => setState(() => _abroad = false),
                  ),
                  _AmountChip(
                    label: trx('Visa or Mastercard, from abroad', 'ቪዛ ወይም ማስተርካርድ፣ ከውጭ አገር'),
                    selected: abroad,
                    onTap: () => setState(() => _abroad = true),
                  ),
                ],
              ),
              if (abroad) ...[
                const SizedBox(height: 10),
                Text(
                  trx(
                    'Your card is charged ${_usd(_topupCents, rate)} and your wallet gets ${_etb(_topupCents)}. 1 US dollar = ${_etb(rate)}.',
                    'ከካርድዎ ${_usd(_topupCents, rate)} ይቀነሳል፤ ወደ ቦርሳዎ ${_etb(_topupCents)} ይገባል። 1 የአሜሪካ ዶላር = ${_etb(rate)}።',
                  ),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: FriendColors.textPrimary),
                ),
              ],
            ],
            const SizedBox(height: 28),
            Text(
              s.activity,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(color: FriendColors.textPrimary),
            ),
            const SizedBox(height: 12),
            transactions.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: FriendLoader(),
              ),
              error: (error, stackTrace) => FriendEmptyState(
                icon: Icons.cloud_off_outlined,
                title: s.couldntLoadTransactions,
                message: s.cantReach,
                ctaLabel: s.retry,
                onCta: () => ref.invalidate(_transactionsProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return FriendEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: s.noActivityYet,
                    message: s.noActivityMessage,
                  );
                }
                return Column(
                  children: [
                    for (final tx in list) ...[
                      _TransactionRow(
                        tx: tx,
                        formatAmount: (c, cur, credit) =>
                            _formatTxAmount(c, cur, s, credit: credit),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: FilledButton(
            onPressed: _busy ? null : _topUp,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: Text(_busy ? s.processingTopUp : presetLabel),
          ),
        ),
      ),
    );
  }
}

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({
    required this.amount,
    required this.currency,
    required this.label,
  });

  final String amount;
  final String currency;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FriendGradientCard(
      gradient: FriendGradients.sunrise,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(label, style: theme.textTheme.labelMedium?.copyWith(color: Colors.white.withValues(alpha: 0.9))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // A large balance shrinks instead of running off the card.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(amount, style: theme.textTheme.displayMedium?.copyWith(color: Colors.white, fontFeatures: friendTabular)),
                const SizedBox(width: 8),
                Text(currency, style: theme.textTheme.titleMedium?.copyWith(color: Colors.white.withValues(alpha: 0.9))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FriendStitchFilterPill(label: label, selected: selected, onTap: onTap);
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({
    required this.tx,
    required this.formatAmount,
  });

  final Map<String, dynamic> tx;
  final String Function(int cents, String currency, bool credit) formatAmount;

  @override
  Widget build(BuildContext context) {
    final cents = (tx['amount_cents'] as num?)?.toInt() ?? 0;
    final currency = tx['currency'] as String? ?? 'ETB';
    final type = tx['type'] as String? ?? 'transaction';
    final created = DateTime.tryParse(tx['created_at'] as String? ?? '');
    final isCredit = type.contains('topup') || type.contains('refund');
    final title = tx['description'] as String? ??
        tx['title'] as String? ??
        _label(type);
    // An unfinished or failed top-up never reached the wallet.
    final note = switch (tx['status']) {
      'pending' || 'processing' => tr('Not finished'),
      'failed' || 'cancelled' => tr('Failed'),
      'refunded' => tr('Refunded'),
      _ => null,
    };
    final moved = note == null || tx['status'] == 'refunded';
    final subtitle = [
      if (created != null) trDate('d MMM', created),
      if (note != null) note,
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: FriendColors.surface,
        borderRadius: BorderRadius.circular(FriendRadii.medium),
        border: Border.all(color: FriendColors.border.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: FriendColors.textPrimary),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: FriendColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          Text(
            type.contains('free') ? 'Free' : formatAmount(cents, currency, isCredit),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: !moved ? FriendColors.textMuted : isCredit ? FriendColors.primary : FriendColors.textPrimary,
                  decoration: moved ? null : TextDecoration.lineThrough,
                ),
          ),
        ],
      ),
    );
  }

  String _label(String type) => switch (type) {
        'topup' => tr('Top-up'),
        'refund' => tr('Refund'),
        'payment' => tr('Payment'),
        'gift' => tr('Gift'),
        _ => type.replaceAll('_', ' '),
      };
}