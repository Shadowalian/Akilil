import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_controller.dart';

/// Step one for a new professional: the account. The router then takes them
/// to their application, which an admin has to approve.
class RegisterProfessionalScreen extends ConsumerStatefulWidget {
  const RegisterProfessionalScreen({super.key});

  @override
  ConsumerState<RegisterProfessionalScreen> createState() => _S();
}

class _S extends ConsumerState<RegisterProfessionalScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name  = TextEditingController();
  final _email = TextEditingController();
  final _pass  = TextEditingController();
  final _pass2 = TextEditingController();
  bool _busy = false;
  String? _pillar;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _pass.dispose();
    _pass2.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pillar == null) {
      setState(() => _error = tr('Choose what you practise.'));
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(authControllerProvider).registerProfessional(
            name: _name.text.trim(),
            email: _email.text.trim(),
            password: _pass.text,
            passwordConfirmation: _pass2.text,
            pillar: _pillar,
          );
    } on DioException catch (e) {
      setState(() {
        _error = apiErrorMessage(e.response?.data, tr('Sign-up failed.'));
      });
    } catch (e) {
      setState(() => _error = e is Exception ? e.toString().replaceFirst('Exception: ', '') : tr('Something went wrong. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(backgroundColor: Colors.transparent),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const FriendAtmosphere(),
          SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BuddySays(
                      size: 112,
                      mood: BuddyMood.wave,
                      title: tr('Apply to be an Akilil Pro'),
                      text: trx(
                        'First your account. Then you send your experience and papers, and our team decides.',
                        'መጀመሪያ መለያዎን ይክፈቱ። ከዚያ የሥራ ልምድዎንና ሰነዶችዎን ይልካሉ፣ ቡድናችንም ይወስናል።',
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(tr('What do you practise?'), style: theme.textTheme.titleMedium),
                    const SizedBox(height: 10),
                    FriendPillarPicker(
                      selectedSlug: _pillar,
                      compact: true,
                      onSelected: (slug) => setState(() => _pillar = slug),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _name,
                      decoration: InputDecoration(labelText: tr('Your name')),
                      validator: (v) =>
                          (v == null || v.trim().length < 2) ? trx('Enter your name', 'ስምዎን ያስገቡ') : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(labelText: tr('Email')),
                      validator: (v) =>
                          (v == null || !v.contains('@')) ? tr('Enter a valid email') : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _pass,
                      obscureText: true,
                      decoration: InputDecoration(labelText: tr('Password')),
                      validator: (v) {
                        if (v == null || v.length < 8) return tr('At least 8 characters');
                        if (!RegExp(r'[A-Z]').hasMatch(v) || !RegExp(r'[a-z]').hasMatch(v) || !RegExp(r'[0-9]').hasMatch(v)) {
                          return tr('Use upper and lower case letters and a number');
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _pass2,
                      obscureText: true,
                      decoration: InputDecoration(labelText: tr('Confirm password')),
                      validator: (v) => v == _pass.text ? null : tr("Passwords don't match"),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
                    ],
                    const SizedBox(height: 24),
                    FriendGlowButton(label: trx('Continue to your application', 'ወደ ማመልከቻዎ ይቀጥሉ'), busy: _busy, expanded: true, onPressed: _submit),
                  ],
                ),
              ),
            ),
          ),
        ),
          ),
        ],
      ),
    );
  }
}