/// Akilil design tokens — v5 "The quiet side of the city".
///
/// Principles
/// - The palette is Addis Ababa's, shared with the Service apps: taxi blue,
///   sun yellow, church-roof green, jacaranda violet, brick.
/// - Blue means "tap this" or "you are here". Yellow marks the one thing to
///   notice and always carries dark text. Red is only for live and urgent.
/// - Page grounds are cool and quiet; the colour comes from the scene
///   (see ui/quiet_city.dart), which follows the light of the hour.
/// - 4-point spacing grid, a short type scale, and few radii.
///
/// Token names from v1 are kept as aliases so every screen keeps compiling.
library;

import 'package:flutter/material.dart';

import '../util/i18n.dart';

class FriendColors {
  FriendColors._();

  // ── Canvas: cool and quiet ───────────────────────────────────────────────
  static const background = Color(0xFFF2F5F8);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceLowest = Color(0xFFFFFFFF);
  static const recessed = Color(0xFFEBEFF4);
  static const surfaceContainer = Color(0xFFEEF2F6);
  static const surfaceContainerHigh = Color(0xFFE5EBF2);
  static const surfaceVariant = Color(0xFFC3CEDB);

  // ── Ink ──────────────────────────────────────────────────────────────────
  static const ink = Color(0xFF0E1B2E);
  static const textPrimary = Color(0xFF0E1B2E);
  static const textSecondary = Color(0xFF46566B);
  static const textMuted = Color(0xFF5C6B80);

  // ── Lines ────────────────────────────────────────────────────────────────
  static const border = Color(0xFFDFE5EC);
  static const borderStrong = Color(0xFFCBD5E1);
  static const divider = Color(0xFFE6EBF1);

  // ── Blue: the action colour ─────────────────────────────────────────────
  /// Carries white text at 6:1.
  static const primary = Color(0xFF1259C9);
  static const primaryDeep = Color(0xFF0B3C8C);
  /// Brick, from the city's walls: warm highlights, never buttons.
  static const orange = Color(0xFFD9603B);
  static const primaryLight = Color(0xFFE5EEFC);
  static const primaryContainer = primaryLight;
  static const onPrimary = Color(0xFFFFFFFF);
  static const onPrimaryContainer = Color(0xFF0B3C8C);

  /// Fill for selected chips, days, times and segments.
  static const selected = primary;

  // ── Lake: calm and trust ─────────────────────────────────────────────────
  static const aqua = Color(0xFF1786B4);
  static const aquaDeep = Color(0xFF0F6388);
  static const aquaLight = Color(0xFFDCF0F8);

  // ── Sun: the one thing to notice ───────────────────────────────────────────────
  static const accent = Color(0xFFFFC21A);
  static const accentDeep = Color(0xFF8A5A00);
  static const accentLight = Color(0xFFFFF3CF);
  static const onAccent = Color(0xFF0E1B2E);
  static const yellow = accent;

  // ── Jacaranda: reflection and faith ───────────────────────────────────────
  static const lavender = Color(0xFF7A5BD0);
  static const lavenderLight = Color(0xFFECE7FB);

  // ── Green: growth and progress ───────────────────────────────────────────
  static const green = Color(0xFF2F8F57);
  static const greenDeep = Color(0xFF14774F);
  static const greenSoft = Color(0xFFDFF3E9);

  // ── Rose: live and urgent ────────────────────────────────────────────────
  static const live = Color(0xFFD8392B);
  static const roseLight = Color(0xFFFCE8E5);

  // ── Status ───────────────────────────────────────────────────────────────
  static const success = greenDeep;
  static const successLight = greenSoft;
  static const warning = accentDeep;
  static const warningLight = accentLight;
  static const error = Color(0xFFC2352A);
  static const errorContainer = Color(0xFFFCE8E5);
  static const onErrorContainer = Color(0xFF7A1C14);
  static const info = aquaDeep;

  // ── Pillars ──────────────────────────────────────────────────────────────
  static const pillarMind = aqua;
  static const pillarMindLight = aquaLight;
  static const pillarSpiritual = lavender;
  static const pillarSpiritualLight = lavenderLight;
  static const pillarCooking = Color(0xFFF0A21C);
  static const pillarCookingLight = accentLight;

  /// The cheerful set used to colour tiles, avatars and charts in turn.
  static const vivid = [primary, green, lavender, orange, aqua, pillarCooking];

  // ── v1/v2 aliases ────────────────────────────────────────────────────────
  static const secondaryFixed = aqua;
  static const secondaryFixedDim = aquaDeep;
  static const wood = lavender;
  static const woodLight = lavenderLight;
  static const woodDeep = Color(0xFF5339A8);
  static const aquaSoft = aquaLight;
  static const sky = aqua;
  static const cream = background;
  static const peach = recessed;
  static const apricot = primaryLight;
  static const sunset = orange;
  static const coral = live;
  static const spark = orange;
  static const inkSoft = primary;
}

class FriendDarkColors {
  FriendDarkColors._();

  static const background = Color(0xFF0C1522);
  static const surface = Color(0xFF142133);
  static const recessed = Color(0xFF1D2C42);

  static const primary = Color(0xFF6FA8FF);
  static const primaryLight = Color(0xFF16336F);
  static const onPrimary = Color(0xFF0B1A33);

  static const accent = Color(0xFFFFC21A);
  static const accentDeep = Color(0xFFD99A00);
  static const onAccent = Color(0xFF0E1B2E);

  static const aqua = primary;
  static const aquaSoft = primaryLight;

  static const textPrimary = Color(0xFFF1F5FA);
  static const textSecondary = Color(0xFFA9B9CD);

  static const border = Color(0xFF26374E);
  static const divider = Color(0xFF1D2C42);

  static const error = Color(0xFFF2B8B5);
  static const info = primary;
}

/// Type sizes. One family (Nunito, with Noto Sans Ethiopic for Amharic).
class FriendTypeScale {
  FriendTypeScale._();
  static const displayLarge = 34.0;
  static const displayMedium = 30.0;
  static const displaySmall = 34.0;
  static const headlineLarge = 28.0; // page titles
  static const headlineMedium = 22.0; // section heroes
  static const headlineSmall = 17.0; // card titles
  static const bodyLarge = 16.0;
  static const bodyMedium = 15.0;
  static const bodySmall = 13.0;
  static const caption = 12.0;
  static const micro = 11.0;
}

/// 4-point spacing grid.
class FriendSpace {
  FriendSpace._();
  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x5 = 20.0;
  static const x6 = 24.0;
  static const x8 = 32.0;
  static const x10 = 40.0;
  static const x14 = 56.0;
}

class FriendRadii {
  FriendRadii._();
  static const small = 8.0; // badges, small tiles
  static const medium = 12.0; // inputs, buttons, list groups
  static const large = 16.0; // buttons, inputs
  static const xl = 24.0;
  static const card = 20.0;
  static const sheet = 28.0;
  static const pill = 999.0; // chips only
}

class FriendElevation {
  FriendElevation._();

  /// Surfaces rely on hairlines; this is a barely-there lift for cards that
  /// sit on paper.
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0A0E1B2E), blurRadius: 2, offset: Offset(0, 1)),
  ];

  /// Floating chrome: the tab bar, sheets, toasts.
  static const List<BoxShadow> raised = [
    BoxShadow(color: Color(0x0F0E1B2E), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x1A0E1B2E), blurRadius: 24, offset: Offset(0, 10)),
  ];

  // v1 names. Buttons no longer glow.
  static const List<BoxShadow> button = [];
  static const List<BoxShadow> glow = [];
  static const List<BoxShadow> glowPressed = [];

  static const List<BoxShadow> focusRing = [
    BoxShadow(color: Color(0x331259C9), blurRadius: 0, spreadRadius: 3),
  ];
}

class FriendLayout {
  FriendLayout._();
  static const horizontal = 20.0;
  static const dockClearance = 24.0; // breathing room above the docked tab bar
  static const sectionGap = 32.0;
  static const maxContentWidth = 560.0;
}

/// v1 gradient tokens, now flat. Kept so older widgets render the new
/// language without a rewrite.
/// Gradients for the few hero surfaces and the primary button.
class FriendGradients {
  FriendGradients._();

  /// Primary surfaces: day-sky blue.
  static const action = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1F6FE0), Color(0xFF1259C9)],
  );

  /// Calm hero (focus cards): the sky into the lake.
  static const calm = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1259C9), Color(0xFF0B3C8C)],
  );

  /// Warm hero (wallet, earnings): dusk over the city.
  static const sunrise = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2B2A72), Color(0xFF8E3A7C), Color(0xFFC24B68)],
  );

  /// Reflective hero (faith, journal): jacaranda into night.
  static const dusk = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7A5BD0), Color(0xFF2B2A72)],
  );

  // v1 names.
  static const spectrum = action;
  static const spectrumHot = action;
  static const spectrumHotPressed = LinearGradient(colors: [Color(0xFF1259C9), Color(0xFF0B3C8C)]);
  static const hero = calm;
  static const accentRing = action;
  static const ink = action;
  static const woodWash = LinearGradient(colors: [FriendColors.recessed, FriendColors.recessed]);

  static LinearGradient cardTint(Color color) {
    final c = Color.alphaBlend(color.withValues(alpha: 0.10), FriendColors.surface);
    return LinearGradient(colors: [c, c]);
  }
}

class FriendGreeting {
  FriendGreeting._();
  static String headline() {
    final h = DateTime.now().hour;
    if (h < 12) return coreTr('Good morning');
    if (h < 17) return coreTr('Good afternoon');
    return coreTr('Good evening');
  }
}

/// The single text style factory. Everything that used Google Fonts at
/// runtime now goes through here, so both apps render one bundled family
/// offline, with Ethiopic glyphs from Noto Sans Ethiopic.
TextStyle friendFont({
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  double? letterSpacing,
  double? height,
  FontStyle? fontStyle,
  TextDecoration? decoration,
  Color? decorationColor,
  List<FontFeature>? fontFeatures,
  TextStyle? textStyle,
}) {
  final base = TextStyle(
    fontFamily: friendFontFamily,
    fontFamilyFallback: const ['NotoSansEthiopic'],
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
    fontStyle: fontStyle,
    decoration: decoration,
    decorationColor: decorationColor,
    fontFeatures: fontFeatures,
  );
  return textStyle == null ? base : textStyle.merge(base);
}

/// The rounded family both apps bundle.
const friendFontFamily = 'Nunito';

/// Tabular figures for prices, times and counts.
const friendTabular = [FontFeature.tabularFigures()];
