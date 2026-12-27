import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/design_tokens.dart';
import '../ui/candy_widgets.dart';
import '../ui/playful.dart';
import '../util/i18n.dart';
import '../util/money.dart';

/// Two-step sign-in, the same in both apps: turn it on with an authenticator
/// app, keep the recovery codes, or turn it off again.
class TwoFactorPage extends StatefulWidget {
  const TwoFactorPage({super.key, required this.dio, required this.onChanged});

  final Dio dio;

  /// The account changed: reload it.
  final Future<void> Function() onChanged;

  @override
  State<TwoFactorPage> createState() => _TwoFactorPageState();
}

class _TwoFactorPageState extends State<TwoFactorPage> {
  final _code = TextEditingController();
  final _password = TextEditingController();
  String? _secret, _link, _error;
  bool? _on; // null until the server has answered
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _tryAgain => coreTrx("Couldn't reach Akilil. Check your connection and try again.", 'አኪሊልን ማግኘት አልተቻለም። ግንኙነትዎን አረጋግጠው እንደገና ይሞክሩ።');

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final res = await widget.dio.post<Map<String, dynamic>>('/auth/2fa/setup');
      if (!mounted) return;
      setState(() {
        _on = res.data?['enabled'] == true;
        _secret = res.data?['secret'] as String?;
        _link = res.data?['otpauth_url'] as String?;
      });
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e.response?.data, _tryAgain));
    }
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      return setState(() => _error = coreTrx('Enter the 6 digits your authenticator app shows.', 'የማረጋገጫ መተግበሪያዎ የሚያሳየውን 6 አሃዝ ያስገቡ።'));
    }
    if (_password.text.isEmpty) {
      return setState(() => _error = coreTrx('Enter your Akilil password.', 'የአኪሊል የይለፍ ቃልዎን ያስገቡ።'));
    }
    final turnOff = _on == true;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.dio.post<Map<String, dynamic>>(
        turnOff ? '/auth/2fa/disable' : '/auth/2fa/confirm',
        data: {'code': code, 'password': _password.text},
      );
      if (!mounted) return;
      _code.clear();
      _password.clear();
      final codes = ((res.data?['recovery_codes'] as List?) ?? const []).cast<String>();
      if (codes.isNotEmpty) {
        await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _RecoveryCodes(codes));
      }
      await widget.onChanged();
      if (mounted) await _load();
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e.response?.data, _tryAgain));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openAuthenticator() async {
    final opened = await launchUrl(Uri.parse(_link!), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!opened && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(coreTrx('No authenticator app found. Install Google Authenticator first.',
            'የማረጋገጫ መተግበሪያ አልተገኘም። መጀመሪያ Google Authenticator ይጫኑ።')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = _on;
    return Scaffold(
      backgroundColor: FriendColors.background,
      body: FriendPageScaffold(
        eyebrow: coreTrx('Security', 'ደህንነት'),
        title: coreTrx('Two-step sign-in', 'ባለ ሁለት ደረጃ መግቢያ'),
        subtitle: on == true
            ? coreTrx('It is on. Signing in needs your password and a code from your authenticator app.',
                'በርቷል። ለመግባት የይለፍ ቃልዎ እና ከማረጋገጫ መተግበሪያዎ የሚገኝ ኮድ ያስፈልጋል።')
            : coreTrx('A code from an authenticator app, such as Google Authenticator, keeps others out even if they know your password.',
                'እንደ Google Authenticator ያለ የማረጋገጫ መተግበሪያ ኮድ፣ ሌሎች የይለፍ ቃልዎን ቢያውቁ እንኳ እንዳይገቡ ያደርጋል።'),
        body: on == null
            ? _error == null
                ? const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: FriendLoader())
                : FriendEmptyState(icon: Icons.cloud_off_outlined, title: _error!, ctaLabel: coreTrx('Try again', 'እንደገና ይሞክሩ'), onCta: _load)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!on && _link != null) ...[
                    Text(coreTrx('1. Add Akilil to your authenticator app', '1. አኪሊልን ወደ ማረጋገጫ መተግበሪያዎ ይጨምሩ'), style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _openAuthenticator,
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: Text(coreTrx('Open my authenticator app', 'የማረጋገጫ መተግበሪያዬን ክፈት')),
                    ),
                    const SizedBox(height: 12),
                    Text(coreTrx('Or scan this from another phone:', 'ወይም ይህን ከሌላ ስልክ ይቃኙ፦'), style: theme.textTheme.bodySmall),
                    const SizedBox(height: 10),
                    Center(child: QrImageView(data: _link!, size: 180, backgroundColor: Colors.white)),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _secret ?? ''));
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(coreTrx('Key copied', 'ቁልፉ ተቀድቷል'))));
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: Text(coreTrx('Copy the key instead', 'በምትኩ ቁልፉን ቅዳ')),
                    ),
                    const SizedBox(height: 20),
                    Text(coreTrx('2. Prove it works', '2. እንደሚሰራ ያረጋግጡ'), style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                  ],
                  if (on) ...[
                    Text(coreTrx('To turn it off, enter a code and your password.', 'ለማጥፋት ኮድ እና የይለፍ ቃልዎን ያስገቡ።'), style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: InputDecoration(labelText: coreTrx('6-digit code', 'ባለ 6 አሃዝ ኮድ'), counterText: ''),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: InputDecoration(labelText: coreTrx('Your Akilil password', 'የአኪሊል የይለፍ ቃልዎ')),
                    onSubmitted: (_) => _busy ? null : _submit(),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.error)),
                    ),
                  const SizedBox(height: 22),
                  FriendGlowButton(
                    label: on ? coreTrx('Turn off', 'አጥፋ') : coreTrx('Turn on', 'አብራ'),
                    expanded: true,
                    onPressed: _busy ? null : _submit,
                  ),
                ],
              ),
      ),
    );
  }
}

class _RecoveryCodes extends StatelessWidget {
  const _RecoveryCodes(this.codes);
  final List<String> codes;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(coreTrx('Save your recovery codes', 'የመልሶ ማግኛ ኮዶችዎን ያስቀምጡ')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(coreTrx("If you lose your phone, these are the only way back in. Each works once. We can't show them again.",
                  'ስልክዎ ከጠፋ መመለሻው መንገድ እነዚህ ብቻ ናቸው። እያንዳንዱ አንድ ጊዜ ይሰራል። እንደገና ልናሳይዎ አንችልም።')),
              const SizedBox(height: 14),
              for (final c in codes) SelectableText(c, style: const TextStyle(fontFamily: 'monospace', height: 1.6)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: codes.join('\n'))),
            child: Text(coreTrx('Copy', 'ቅዳ')),
          ),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(coreTrx("I've saved them", 'አስቀምጫለሁ'))),
        ],
      );
}
