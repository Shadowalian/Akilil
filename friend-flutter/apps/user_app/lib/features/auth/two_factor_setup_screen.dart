import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_controller.dart';

/// Two-step sign-in, opened from Profile or Settings.
class TwoFactorSetupScreen extends ConsumerWidget {
  const TwoFactorSetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TwoFactorPage(
        dio: ref.read(dioProvider),
        onChanged: ref.read(authControllerProvider).refreshUser,
      );
}
