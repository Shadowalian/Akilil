import 'package:friend_user/l10n/tr.dart';

import 'package:flutter/material.dart';

import 'package:core/core.dart';

/// Akilil brand mark — open spectrum arc + warm core (matches website SVG).
class BrandAssets {
  BrandAssets._();

  /// The Akilil mark: an open ring around a sunny core.
  static Widget mark({double size = 56, Color color = FriendColors.aqua, Color core = FriendColors.accent}) {
    return AkililMark(size: size, ring: color, core: core);
  }

  /// Mark plus wordmark, for the top of auth screens.
  static Widget logo({double size = 26, bool onSky = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        onSky ? mark(size: size, color: Colors.white) : mark(size: size),
        const SizedBox(width: 8),
        Text(
          tr('Akilil'),
          style: friendFont(
            fontWeight: FontWeight.w800,
            fontSize: size * (onSky ? 0.86 : 0.72),
            color: onSky ? Colors.white : FriendColors.textPrimary,
            letterSpacing: -0.4,
            height: 1,
          ),
        ),
      ],
    );
  }
}

