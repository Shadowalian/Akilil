import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../l10n/tr.dart';

/// The server's smallest withdrawal.
const minWithdrawalCents = 1000;

/// Withdraws to the saved account; asks for one first if there is none.
/// Returns the payout, or null when the person changed their mind.
Future<Map<String, dynamic>?> withdraw(
  BuildContext context,
  Dio dio, {
  required int availableCents,
  required String currency,
}) async {
  final res = await dio.get<Map<String, dynamic>>('/professional/payout-account');
  if (!context.mounted) return null;
  final banks = ((res.data?['banks'] as List?) ?? const []).cast<Map<String, dynamic>>();
  var account = res.data?['account'] as Map<String, dynamic>?;
  account ??= await _sheet(context, _AccountForm(dio: dio, banks: banks));
  if (account == null || !context.mounted) return null;
  return _sheet(
    context,
    _WithdrawForm(dio: dio, banks: banks, account: account, availableCents: availableCents, currency: currency),
  );
}

Future<Map<String, dynamic>?> _sheet(BuildContext context, Widget child) =>
    showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 20 + MediaQuery.viewInsetsOf(c).bottom),
          child: child,
        ),
      ),
    );

String _message(DioException e) =>
    apiErrorMessage(e.response?.data, trx('Network error. Check your connection.', 'የኔትወርክ ችግር። ግንኙነትዎን ያረጋግጡ።'));

class _WithdrawForm extends StatefulWidget {
  const _WithdrawForm({
    required this.dio,
    required this.banks,
    required this.account,
    required this.availableCents,
    required this.currency,
  });

  final Dio dio;
  final List<Map<String, dynamic>> banks;
  final Map<String, dynamic> account;
  final int availableCents;
  final String currency;

  @override
  State<_WithdrawForm> createState() => _WithdrawFormState();
}

class _WithdrawFormState extends State<_WithdrawForm> {
  late var _account = widget.account;
  late final _amount = TextEditingController(text: _plain(widget.availableCents));
  var _busy = false;
  String? _error;

  static String _plain(int cents) => cents % 100 == 0 ? '${cents ~/ 100}' : (cents / 100).toStringAsFixed(2);

  int get _cents => ((double.tryParse(_amount.text.trim().replaceAll(',', '')) ?? 0) * 100).round();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final cents = _cents;
    if (cents < minWithdrawalCents || cents > widget.availableCents) {
      final from = formatMoney(minWithdrawalCents, widget.currency);
      final to = formatMoney(widget.availableCents, widget.currency);
      setState(() => _error = trx('Enter an amount from $from to $to.', 'ከ$from እስከ $to ያስገቡ።'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.dio.post<Map<String, dynamic>>('/professional/payouts', data: {'amount_cents': cents});
      final body = res.data ?? const <String, dynamic>{};
      if (mounted) Navigator.of(context).pop((body['data'] as Map<String, dynamic>?) ?? body);
    } on DioException catch (e) {
      if (!mounted) return;
      if (e.response == null) {
        // It may have gone through. Close, so the list shows what happened
        // instead of inviting a second withdrawal.
        Navigator.of(context).pop();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(trx('The connection dropped. Check your payouts below before trying again.',
              'ግንኙነቱ ተቋርጧል። እንደገና ከመሞከርዎ በፊት ከታች ያሉትን ክፍያዎች ይመልከቱ።')),
        ));
        return;
      }
      setState(() {
        _busy = false;
        _error = _message(e);
      });
    }
  }

  Future<void> _change() async {
    final next = await _sheet(context, _AccountForm(dio: widget.dio, banks: widget.banks));
    if (next != null && mounted) setState(() => _account = next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(trx('Withdraw', 'ገንዘብ ያውጡ'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: theme.textTheme.headlineMedium,
          decoration: InputDecoration(suffixText: widget.currency, errorText: _error, errorMaxLines: 3),
        ),
        const SizedBox(height: 14),
        CandyCard(
          padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_account['bank_name']}  ${_account['account_number']}', style: theme.textTheme.titleSmall),
                    Text('${_account['account_name']}', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              TextButton(onPressed: _busy ? null : _change, child: Text(trx('Change', 'ቀይር'))),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FriendGlowButton(
          label: _busy ? trx('Sending…', 'በመላክ ላይ…') : trx('Withdraw now', 'አሁን ያውጡ'),
          expanded: true,
          onPressed: _busy ? null : _send,
        ),
      ],
    );
  }
}

class _AccountForm extends StatefulWidget {
  const _AccountForm({required this.dio, required this.banks});

  final Dio dio;
  final List<Map<String, dynamic>> banks;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  late String? _slug = widget.banks.isEmpty ? null : widget.banks.first['slug'] as String;
  final _number = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  var _busy = false;
  String? _error;

  bool get _phone => widget.banks.any((b) => b['slug'] == _slug && b['type'] == 'mobile_money');

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_slug == null || _number.text.trim().isEmpty || _name.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = trx('Fill in every box.', 'ሁሉንም ይሙሉ።'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.dio.put<Map<String, dynamic>>('/professional/payout-account', data: {
        'bank_slug': _slug,
        'account_number': _number.text.trim(),
        'account_name': _name.text.trim(),
        'password': _password.text,
      });
      if (mounted) Navigator.of(context).pop(res.data?['account'] as Map<String, dynamic>?);
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _message(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(trx('Where should we send your money?', 'ገንዘብዎን የት እንላክ?'), style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _slug,
          isExpanded: true,
          items: [
            for (final b in widget.banks)
              DropdownMenuItem(value: b['slug'] as String, child: Text('${b['name']}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: _busy ? null : (v) => setState(() => _slug = v),
          decoration: InputDecoration(labelText: trx('Bank or mobile wallet', 'ባንክ ወይም የሞባይል ገንዘብ')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _number,
          enabled: !_busy,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: _phone ? trx('Phone number', 'ስልክ ቁጥር') : trx('Account number', 'የሒሳብ ቁጥር'),
            hintText: _phone ? '0911 234 567' : null,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          enabled: !_busy,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: trx('Name on the account', 'በሒሳቡ ላይ ያለው ስም')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          enabled: !_busy,
          obscureText: true,
          decoration: InputDecoration(
            labelText: trx('Your Akilil password', 'የአኪሊል የይለፍ ቃልዎ'),
            helperText: trx('So nobody else can change where your money goes.', 'ሌላ ሰው ገንዘብዎ የሚሄድበትን እንዳይቀይር።'),
            helperMaxLines: 2,
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: theme.textTheme.bodyMedium?.copyWith(color: FriendColors.error)),
        ],
        const SizedBox(height: 18),
        FriendGlowButton(
          label: _busy ? trx('Saving…', 'በማስቀመጥ ላይ…') : trx('Save', 'አስቀምጥ'),
          expanded: true,
          onPressed: _busy ? null : _save,
        ),
      ],
    );
  }
}
