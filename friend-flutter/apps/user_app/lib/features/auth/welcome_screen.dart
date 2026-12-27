import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:core/core.dart';

import '../../l10n/app_locale.dart';
import '../../l10n/language_toggle.dart';
import '../../l10n/tr.dart';
import '../../router.dart';
import '../brand/brand_assets.dart';

/// First screen. One line on what Akilil is, over the lakeside scene; the
/// three kinds of people you can reach; and one clear way in.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final theme = Theme.of(context);

    final pillars = [
      (AkililPillars.psychiatry, tr('Therapists and psychiatrists'), tr('Licensed, and checked by our team')),
      (AkililPillars.spiritualPsychiatry, tr('Faith-aware counsellors'), tr('Care that respects what you believe')),
      (AkililPillars.cooking, tr('Chefs'), tr('Cook along live, recipes sent ahead')),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: FriendColors.background,
        // The scene takes the height the words leave free. On a short phone,
        // or with large text, the page scrolls instead.
        body: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(child: QuietCity(lanterns: 5, calm: MediaQuery.paddingOf(context).top + 150)),
                          FriendContentWidth(
                            maxWidth: 480,
                            child: Padding(
                              // Room below the headline for the city.
                              padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 12, 24, 230),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: BrandAssets.logo(size: 30, onSky: true),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const LanguageToggle(compact: true),
                                    ],
                                  ),
                                  const SizedBox(height: 22),
                                  Semantics(
                                    header: true,
                                    child: Text(s.welcomeHeadline, style: theme.textTheme.displayMedium?.copyWith(color: Colors.white)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const WovenBand(),
                    SafeArea(
                      top: false,
                      child: FriendContentWidth(
                        maxWidth: 480,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (pillar, title, subtitle) in pillars)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Row(
                                    children: [
                                      FriendIconTile(icon: pillar.icon, color: pillar.color, size: 42),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(title, style: theme.textTheme.titleSmall),
                                            const SizedBox(height: 1),
                                            Text(subtitle, style: theme.textTheme.bodySmall),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.verified_user_rounded, size: 16, color: FriendColors.green),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text('${s.welcomeVerifiedBold} ${s.welcomeVerifiedRest}', style: theme.textTheme.bodySmall),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              FriendGlowButton(
                                label: s.getStarted,
                                expanded: true,
                                onPressed: () => context.go(AppRoutes.onboarding),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 48,
                                child: TextButton(
                                  onPressed: () => context.go(AppRoutes.login),
                                  child: Text(s.alreadyHaveAccountLink),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
