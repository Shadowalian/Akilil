import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';
import 'playful.dart';

enum BuddyMood { happy, cheer, wave, worried, sleepy }

/// Akilil's companion: the brand mark brought to life. The sunny core is the
/// face and the open aqua ring is the halo around it.
class AkililBuddy extends StatefulWidget {
  const AkililBuddy({super.key, this.size = 120, this.mood = BuddyMood.happy});

  final double size;
  final BuddyMood mood;

  @override
  State<AkililBuddy> createState() => _AkililBuddyState();
}

class _AkililBuddyState extends State<AkililBuddy> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    friendReduceMotion(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox.square(
            dimension: widget.size,
            child: CustomPaint(painter: _BuddyPainter(_c, widget.mood)),
          ),
        ),
      );
}

class _BuddyPainter extends CustomPainter {
  _BuddyPainter(this.t, this.mood) : super(repaint: t);

  final Animation<double> t;
  final BuddyMood mood;

  static const _amber = Color(0xFFF0A21C);

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 100 × 100 board.
    canvas.scale(size.width / 100, size.height / 100);
    final wave = math.sin(t.value * math.pi * 2 * (mood == BuddyMood.cheer ? 4 : 2));
    final lift = switch (mood) {
      BuddyMood.cheer => 7 * wave.abs(),
      BuddyMood.sleepy => 1.2 * wave,
      _ => 2.2 * wave,
    };

    // Ground shadow shrinks as the buddy rises.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 95), width: 40 - lift, height: 6),
      Paint()..color = FriendColors.ink.withValues(alpha: 0.10),
    );
    canvas.translate(0, -lift);

    Paint line(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = c;

    const c = Offset(50, 50);

    // Halo.
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(0.06 * wave)
      ..drawArc(Rect.fromCircle(center: const Offset(0, 1.5), radius: 40), -math.pi * 0.15, math.pi * 1.55, false, line(FriendColors.aquaDeep, 7.5))
      ..drawArc(Rect.fromCircle(center: Offset.zero, radius: 40), -math.pi * 0.15, math.pi * 1.55, false, line(FriendColors.aqua, 7.5))
      ..restore();

    // Feet, then arms, behind the body.
    for (final s in [-1.0, 1.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(50 + s * 10, 80), width: 15, height: 9), Paint()..color = FriendColors.orange);
    }
    void arm(double side, double angle) {
      canvas
        ..save()
        ..translate(50 + side * 24, 56)
        ..rotate(angle * side)
        ..drawLine(Offset.zero, Offset(side * 12, 0), line(_amber, 7))
        ..restore();
    }

    switch (mood) {
      case BuddyMood.cheer:
        arm(-1, -1.0 - 0.25 * wave);
        arm(1, -1.0 - 0.25 * wave);
      case BuddyMood.wave:
        arm(-1, 0.7);
        arm(1, -0.95 + 0.4 * wave);
      default:
        arm(-1, 0.7);
        arm(1, 0.7);
    }

    // Body.
    canvas
      ..drawCircle(const Offset(50, 54), 28, Paint()..color = _amber)
      ..drawCircle(const Offset(50, 51), 28, Paint()..color = FriendColors.accent)
      ..drawOval(Rect.fromCenter(center: const Offset(41, 33), width: 13, height: 6), Paint()..color = const Color(0x80FFFFFF));

    // Cheeks.
    for (final s in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(50 + s * 18, 57), width: 8, height: 5.5),
        Paint()..color = FriendColors.orange.withValues(alpha: 0.45),
      );
    }

    // Eyes: a blink near the end of each loop.
    final blink = t.value > 0.93 && t.value < 0.965;
    final ink = Paint()..color = FriendColors.ink;
    for (final s in [-1.0, 1.0]) {
      final e = Offset(50 + s * 10, 48);
      if (mood == BuddyMood.sleepy || blink) {
        canvas.drawArc(Rect.fromCenter(center: e, width: 9, height: 6), 0.2, math.pi - 0.4, false, line(FriendColors.ink, 2.6));
      } else if (mood == BuddyMood.cheer) {
        canvas.drawArc(Rect.fromCenter(center: e.translate(0, 2), width: 10, height: 10), math.pi + 0.25, math.pi - 0.5, false, line(FriendColors.ink, 3));
      } else {
        canvas
          ..drawOval(Rect.fromCenter(center: e, width: 8.5, height: 11), ink)
          ..drawCircle(e.translate(1.4, -2.4), 1.8, Paint()..color = Colors.white);
      }
      if (mood == BuddyMood.worried) {
        canvas.drawLine(e + Offset(-s * 4, -11), e + Offset(s * 4, -8.5), line(FriendColors.ink, 2.4));
      }
    }

    // Mouth.
    switch (mood) {
      case BuddyMood.worried:
        canvas.drawArc(Rect.fromCenter(center: const Offset(50, 65), width: 12, height: 9), math.pi + 0.3, math.pi - 0.6, false, line(FriendColors.ink, 2.8));
      case BuddyMood.sleepy:
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 61), width: 5, height: 5 + wave), ink);
      default:
        final open = mood != BuddyMood.happy;
        if (open) {
          final m = Path()
            ..moveTo(42, 56)
            ..quadraticBezierTo(50, 58.5, 58, 56)
            ..quadraticBezierTo(57, 68, 50, 68)
            ..quadraticBezierTo(43, 68, 42, 56)
            ..close();
          canvas
            ..drawPath(m, ink)
            ..save()
            ..clipPath(m)
            ..drawCircle(const Offset(50, 69), 5.5, Paint()..color = FriendColors.live)
            ..restore();
        } else {
          canvas.drawArc(Rect.fromCenter(center: const Offset(50, 56), width: 15, height: 12), 0.3, math.pi - 0.6, false, line(FriendColors.ink, 3));
        }
    }

    if (mood == BuddyMood.sleepy) {
      for (var i = 0; i < 2; i++) {
        final p = (t.value * 2 + i * 0.5) % 1;
        final o = Offset(78 + p * 8, 34 - p * 22);
        final z = 3.0 + p * 3;
        canvas.drawPath(
          Path()
            ..moveTo(o.dx, o.dy)
            ..relativeLineTo(z, 0)
            ..relativeLineTo(-z, z)
            ..relativeLineTo(z, 0),
          line(FriendColors.lavender.withValues(alpha: 1 - p), 2),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BuddyPainter old) => old.mood != mood;
}

/// The buddy saying something, beside its speech bubble.
class BuddySays extends StatelessWidget {
  const BuddySays({super.key, required this.text, this.title, this.mood = BuddyMood.happy, this.size = 96});

  final String text;
  final String? title;
  final BuddyMood mood;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Row(
      children: [
        AkililBuddy(size: size, mood: mood),
        const SizedBox(width: 4),
        Expanded(
          child: FriendPopIn(
            child: CustomPaint(
              painter: const _BubblePainter(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(26, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null) ...[
                      Semantics(header: true, child: Text(title!, style: theme.titleLarge)),
                      const SizedBox(height: 2),
                    ],
                    Text(text, style: theme.bodyMedium?.copyWith(color: FriendColors.textSecondary, height: 1.35)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BubblePainter extends CustomPainter {
  const _BubblePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const tail = 12.0;
    final y = size.height / 2;
    final path = Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(tail, 1, size.width - 1, size.height - 1), const Radius.circular(18))),
      Path()
        ..moveTo(tail + 2, y - 9)
        ..lineTo(1, y)
        ..lineTo(tail + 2, y + 9)
        ..close(),
    );
    canvas
      ..drawPath(path, Paint()..color = FriendColors.surface)
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = FriendColors.border,
      );
  }

  @override
  bool shouldRepaint(_BubblePainter old) => false;
}
