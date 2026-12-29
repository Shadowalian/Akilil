import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:friend_professional/features/auth/app_lock_controller.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';


import '../../l10n/language.dart';
import '../studio/studio_screens.dart';

import '../auth/auth_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider).valueOrNull ?? const <String, dynamic>{};
    final user = ref.watch(currentUserProvider);
    final theme = Theme.of(context);
    final status = profile['verification_status'];

    Future<void> signOut() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('Sign out?')),
          content: Text(tr('You will need your email and password to sign back in.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Log out')),
            ),
          ],
        ),
      );
      if (ok == true) await ref.read(authControllerProvider).logout();
    }

    Future<void> deleteAccount() async {
      final password = TextEditingController();
      final code = TextEditingController();
      final needsCode = user?.totpEnabled == true;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('Delete account?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr('This removes your profile, documents and messages. Payment records stay, without your name.')),
              const SizedBox(height: 12),
              TextField(controller: password, obscureText: true, decoration: InputDecoration(labelText: tr('Password'))),
              if (needsCode) ...[
                const SizedBox(height: 8),
                TextField(controller: code, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Authenticator code'))),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(c, true),
              child: Text(tr('Delete account')),
            ),
          ],
        ),
      );
      if (ok != true) {
        password.dispose();
        code.dispose();
        return;
      }
      try {
        await ref.read(authControllerProvider).deleteAccount(password: password.text, code: code.text);
      } on DioException catch (e) {
        if (!context.mounted) return;
        final data = e.response?.data;
        final message = data is Map && data['message'] is String ? data['message'] as String : tr('Could not delete the account.');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      } finally {
        password.dispose();
        code.dispose();
      }
    }

    Widget group(String label, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 10),
                child: Text(label, style: theme.textTheme.titleLarge),
              ),
              FriendListGroup(children: children),
            ],
          ),
        );

    return Material(
      color: FriendColors.background,
      child: SafeArea(
        bottom: false,
        child: FriendContentWidth(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 24, FriendLayout.horizontal, 40),
            children: [
              FriendGradientCard(
                gradient: FriendGradients.action,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: FriendAvatar(initials: personInitial(user?.name, 'P'), size: 72, verified: status == 'approved'),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              user?.name ?? '',
                              style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            user?.email ?? '',
                            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (status != null && status != 'approved') ...[
                const SizedBox(height: 16),
                CandyCard(
                  tint: FriendColors.accent,
                  child: Row(
                    children: [
                      const Icon(Icons.hourglass_top_rounded, color: FriendColors.warning),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          tr('Under review — clients cannot book you yet'),
                          style: theme.textTheme.bodySmall?.copyWith(color: FriendColors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),
              group(tr('Your practice'), [
                FriendMenuTile(icon: Icons.people_rounded, title: tr('Clients'), color: FriendColors.lavender, onTap: () => context.push('/clients')),
                FriendMenuTile(
                  icon: Icons.chat_bubble_rounded,
                  title: tr('Messages'), color: FriendColors.aqua,
                  subtitle: tr('Private threads with your clients'),
                  trailing: CountOrArrow(ref.watch(unreadMessagesProvider)),
                  onTap: () => context.push('/messages'),
                ),
                FriendMenuTile(
                  icon: Icons.edit_rounded,
                  title: tr('Practice profile'), color: FriendColors.orange,
                  subtitle: tr('Bio, price, accepting clients'),
                  onTap: () => context.push('/care-settings'),
                ),
                if (profile['is_chef'] == true)
                  FriendMenuTile(
                    icon: Icons.restaurant_menu_rounded,
                    title: tr('My recipes'), color: FriendColors.accent,
                    subtitle: tr('Required for every cooking session'),
                    onTap: () => context.push('/recipes'),
                  ),
                if (profile['can_go_live'] == true)
                  FriendMenuTile(
                    icon: Icons.sensors_rounded,
                    title: tr('Go live'), color: FriendColors.live,
                    subtitle: tr('Broadcast to many, receive gifts'),
                    onTap: () => context.push('/live'),
                  ),
                FriendMenuTile(
                  icon: Icons.savings_rounded,
                  title: tr('Earnings & payouts'), color: FriendColors.green,
                  subtitle: tr('What you earned and withdrawals'),
                  onTap: () => context.push('/earnings'),
                ),
              ]),
              group(tr('Account'), [
                FriendMenuTile(
                  icon: Icons.shield_rounded,
                  title: tr('Two-factor authentication'), color: FriendColors.aquaDeep,
                  subtitle: user?.totpEnabled == true ? tr('Enabled') : tr('Recommended'),
                  onTap: () => context.push('/2fa-setup'),
                ),
                const _AppLockTile(),
                FriendMenuTile(icon: Icons.translate_rounded, title: tr('Language'), color: FriendColors.orange, trailing: const ProLanguageSwitch()),
                FriendMenuTile(
                  icon: Icons.mail_rounded,
                  title: tr('Support'), color: FriendColors.aqua,
                  subtitle: 'help@akilil.app',
                  onTap: () => openOutside(context, Uri.parse('mailto:help@akilil.app'), shown: 'help@akilil.app'),
                ),
              ]),
              FriendListGroup(
                children: [
                  FriendMenuTile(icon: Icons.logout_rounded, title: tr('Log out'), destructive: true, onTap: signOut),
                  FriendMenuTile(icon: Icons.delete_outline_rounded, title: tr('Delete account'), destructive: true, onTap: deleteAccount),
                ],
              ),
              const SizedBox(height: 24),
              Center(child: Text(tr('Akilil Pro v1.0.0'), style: theme.textTheme.labelSmall)),
            ],
          ),
        ),
      ),
    );
  }
}


/// Opt-in fingerprint/face lock, asked after 5 minutes away.
class _AppLockTile extends ConsumerStatefulWidget {
  const _AppLockTile();

  @override
  ConsumerState<_AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends ConsumerState<_AppLockTile> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    final lock = ref.read(appLockProvider.notifier);
    lock.ensureInitialized().then((_) {
      if (mounted) setState(() => _on = lock.biometricEnabled);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FriendMenuTile(
      icon: Icons.fingerprint_rounded,
      title: tr('App lock'), color: FriendColors.lavender,
      subtitle: tr('Ask for your fingerprint after 5 minutes away'),
      trailing: Switch(
        value: _on,
        onChanged: (v) {
          setState(() => _on = v);
          ref.read(appLockProvider.notifier).setBiometricEnabled(enabled: v);
        },
      ),
    );
  }
}
