import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:core/core.dart';

/// Smoke tests for the design tokens — catches accidental hex edits
/// or theme regressions during refactors.
///
void main() {
  test('light palette matches the quiet city tokens', () {
    expect(FriendColors.background.toARGB32(), 0xFFF2F5F8); // cool paper
    expect(FriendColors.primary.toARGB32(), 0xFF1259C9); // blue, readable under white text
    expect(FriendColors.orange.toARGB32(), 0xFFD9603B);
    expect(FriendColors.aqua.toARGB32(), 0xFF1786B4);
    expect(FriendColors.accent.toARGB32(), 0xFFFFC21A); // amber
    expect(FriendColors.textPrimary.toARGB32(), 0xFF0E1B2E);
    expect(FriendColors.selected, FriendColors.primary);
  });

  test('white text on the action colour passes WCAG AA (4.5:1)', () {
    double lum(Color c) => c.computeLuminance();
    final ratio = (lum(Colors.white) + 0.05) / (lum(FriendColors.primary) + 0.05);
    expect(ratio, greaterThanOrEqualTo(4.5));
  });

  test('light and dark backgrounds are demonstrably different', () {
    expect(
      FriendColors.background.toARGB32(),
      isNot(equals(FriendDarkColors.background.toARGB32())),
    );
  });

  test('type scale matches the design system', () {
    expect(FriendTypeScale.displayLarge, 34.0);
    expect(FriendTypeScale.headlineLarge, 28.0);
    expect(FriendTypeScale.headlineMedium, 22.0);
    expect(FriendTypeScale.bodyLarge, 16.0);
    expect(FriendTypeScale.bodyMedium, 15.0);
    expect(FriendTypeScale.bodySmall, 13.0);
  });

  test('radii match the design system', () {
    expect(FriendRadii.small, 8.0);
    expect(FriendRadii.medium, 12.0);
    expect(FriendRadii.large, 16.0);
    expect(FriendRadii.pill, 999.0);
  });

  test('token constants are immutable (const-equals check)', () {
    const a = FriendColors.primary;
    const b = FriendColors.primary;
    expect(identical(a, b), isTrue);
  });

  testWidgets('candy widgets render their content', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CandyGradientHeader(title: 'Good day', subtitle: 'A small step.'),
              CandyCard(tint: FriendColors.primary, child: Text('Next session')),
              FriendStatusChip(label: 'Confirmed', color: FriendColors.primary),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Good day'), findsOneWidget);
    expect(find.text('A small step.'), findsOneWidget);
    expect(find.text('Next session'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget); // sentence case, never shouted
  });

  testWidgets('FriendEmptyState fires its CTA', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FriendEmptyState(
            icon: Icons.event_busy_outlined,
            title: 'No slots on this day',
            message: 'Try another date.',
            ctaLabel: 'Retry',
            onCta: () => tapped++,
          ),
        ),
      ),
    );

    expect(find.text('No slots on this day'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(tapped, 1);
  });
}
