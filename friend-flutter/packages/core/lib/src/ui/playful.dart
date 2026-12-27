/// The playful layer: chunky pressable surfaces, motion and progress.
///
/// Every surface you can tap has a darker lip under it and sinks onto that
/// lip while pressed. Motion is short, and stops when the phone asks for
/// reduced motion.
library;

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/design_tokens.dart';
import 'woven.dart';

bool friendReduceMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

// ─── Chunky shape ───────────────────────────────────────────────────────────

/// A rounded rectangle standing on a solid lip. [press] runs from 0 (raised)
/// to 1 (flat on the lip). Works anywhere a shape does, including themes.
class FriendChunkyBorder extends OutlinedBorder {
  const FriendChunkyBorder({
    super.side,
    this.radius = 16,
    this.lip = 4,
    this.press = 0,
    this.lipColor = const Color(0x38000000),
  });

  final double radius;
  final double lip;
  final double press;

  /// Drawn over the fill, so the translucent default darkens any colour.
  final Color lipColor;

  Rect _outer(Rect r) => Rect.fromLTRB(r.left, r.top + lip * press, r.right, r.bottom);
  RRect _round(Rect r) => RRect.fromRectAndRadius(r, Radius.circular(math.min(radius, r.shortestSide / 2)));
  RRect _face(Rect r) {
    final o = _outer(r);
    return _round(Rect.fromLTRB(o.left, o.top, o.right, math.max(o.top, o.bottom - lip * (1 - press))));
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_round(_outer(rect)));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_face(rect));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final face = _face(rect);
    if (lip > 0 && press < 1) {
      canvas.drawPath(
        Path.combine(PathOperation.difference, getOuterPath(rect), Path()..addRRect(face)),
        Paint()..color = lipColor,
      );
    }
    if (side.style != BorderStyle.none && side.width > 0) {
      canvas.drawRRect(face.deflate(side.width / 2), side.toPaint());
    }
  }

  @override
  FriendChunkyBorder copyWith({BorderSide? side, double? press}) => FriendChunkyBorder(
        side: side ?? this.side,
        radius: radius,
        lip: lip,
        press: press ?? this.press,
        lipColor: lipColor,
      );

  @override
  ShapeBorder scale(double t) => FriendChunkyBorder(
        side: side.scale(t),
        radius: radius * t,
        lip: lip * t,
        press: press,
        lipColor: lipColor,
      );

  static FriendChunkyBorder _lerp(FriendChunkyBorder a, FriendChunkyBorder b, double t) => FriendChunkyBorder(
        side: BorderSide.lerp(a.side, b.side, t),
        radius: lerpDouble(a.radius, b.radius, t)!,
        lip: lerpDouble(a.lip, b.lip, t)!,
        press: lerpDouble(a.press, b.press, t)!,
        lipColor: Color.lerp(a.lipColor, b.lipColor, t)!,
      );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is FriendChunkyBorder ? _lerp(a, this, t) : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is FriendChunkyBorder ? _lerp(this, b, t) : super.lerpTo(b, t);

  @override
  bool operator ==(Object other) =>
      other is FriendChunkyBorder &&
      other.side == side &&
      other.radius == radius &&
      other.lip == lip &&
      other.press == press &&
      other.lipColor == lipColor;

  @override
  int get hashCode => Object.hash(side, radius, lip, press, lipColor);
}

const friendPressTime = Duration(milliseconds: 70);

/// The shape and label movement shared by every Material button in the theme.
ButtonStyle friendChunkyStyle({Color lipColor = const Color(0x38000000), double radius = 16, double lip = 4}) {
  return ButtonStyle(
    animationDuration: friendPressTime,
    splashFactory: NoSplash.splashFactory,
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStateProperty.resolveWith((s) => FriendChunkyBorder(
          radius: radius,
          lip: lip,
          press: s.contains(WidgetState.pressed) ? 1 : 0,
          lipColor: s.contains(WidgetState.disabled) ? const Color(0x14000000) : lipColor,
        )),
    // The label sits on the face, not in the middle of face plus lip.
    foregroundBuilder: (context, states, child) => AnimatedContainer(
      duration: friendPressTime,
      transform: Matrix4.translationValues(0, states.contains(WidgetState.pressed) ? lip / 2 : -lip / 2, 0),
      child: child,
    ),
  );
}

/// A surface that sinks when tapped. Without [onTap] it is a flat card.
class FriendChunky extends StatefulWidget {
  const FriendChunky({
    super.key,
    required this.child,
    this.onTap,
    this.color = FriendColors.surface,
    this.gradient,
    this.border = FriendColors.border,
    this.lipColor,
    this.radius = 20,
    this.lip = 4,
    this.padding = EdgeInsets.zero,
    this.raised,
    this.semanticLabel,
    this.selected,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final Gradient? gradient;
  final Color? border;
  final Color? lipColor;
  final double radius;
  final double lip;
  final EdgeInsetsGeometry padding;

  /// Show the lip. Defaults to whether it can be tapped.
  final bool? raised;
  final String? semanticLabel;
  final bool? selected;

  @override
  State<FriendChunky> createState() => _FriendChunkyState();
}

class _FriendChunkyState extends State<FriendChunky> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final raised = widget.raised ?? widget.onTap != null;
    final lip = raised ? widget.lip : 0.0;
    final shape = FriendChunkyBorder(
      side: widget.border == null ? BorderSide.none : BorderSide(color: widget.border!, width: 2),
      radius: widget.radius,
      lip: lip,
      press: _down ? 1 : 0,
      lipColor: widget.lipColor ?? (widget.border ?? const Color(0x38000000)),
    );
    return Semantics(
      button: widget.onTap != null ? true : null,
      label: widget.semanticLabel,
      selected: widget.selected,
      child: AnimatedContainer(
        duration: friendPressTime,
        decoration: ShapeDecoration(
          color: widget.gradient == null ? widget.color : null,
          gradient: widget.gradient,
          shape: shape,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            splashFactory: NoSplash.splashFactory,
            highlightColor: Colors.transparent,
            hoverColor: Colors.transparent,
            customBorder: shape,
            onTap: widget.onTap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    widget.onTap!();
                  },
            onHighlightChanged: widget.onTap == null ? null : (v) => setState(() => _down = v),
            child: AnimatedPadding(
              duration: friendPressTime,
              padding: EdgeInsets.only(top: _down ? lip : 0, bottom: _down ? 0 : lip),
              child: Padding(padding: widget.padding, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Motion ─────────────────────────────────────────────────────────────────

/// Pops its child in from slightly below. [index] staggers a list.
class FriendPopIn extends StatefulWidget {
  const FriendPopIn({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  State<FriendPopIn> createState() => _FriendPopInState();
}

class _FriendPopInState extends State<FriendPopIn> with SingleTickerProviderStateMixin {
  late final int _wait = math.min(widget.index, 8) * 55;
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: 420 + _wait));
  late final _t = CurvedAnimation(parent: _c, curve: Interval(_wait / (420 + _wait), 1, curve: Curves.easeOutBack));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    friendReduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (_, child) => Opacity(
          opacity: _t.value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 26 * (1 - _t.value)),
            child: Transform.scale(scale: 0.94 + 0.06 * _t.value, child: child),
          ),
        ),
      );
}

/// A number that counts up to its value.
class FriendCountUp extends StatelessWidget {
  const FriendCountUp({super.key, required this.value, required this.format, this.style});

  final double value;
  final String Function(double v) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: friendReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text(format(v), style: style, maxLines: 1, softWrap: false),
      );
}

/// Progress as cloth on a loom: what is done is woven, what is left is thread.
class FriendProgressBar extends StatelessWidget {
  const FriendProgressBar({super.key, required this.value, this.color = FriendColors.primary, this.height = 16, this.track = FriendColors.recessed});

  final double value;

  /// Ground colour of the cloth.
  final Color color;
  final double height;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      value: '${(value * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: ColoredBox(
          color: track,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
            duration: friendReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 900),
            curve: Curves.easeInOutCubic,
            builder: (_, v, __) => WovenBand(height: height, progress: v, ground: color),
          ),
        ),
      ),
    );
  }
}

/// Three bouncing dots in brand colours; the only loader in the apps.
class FriendLoader extends StatefulWidget {
  const FriendLoader({super.key, this.size = 14});

  final double size;

  @override
  State<FriendLoader> createState() => _FriendLoaderState();
}

class _FriendLoaderState extends State<FriendLoader> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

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
  Widget build(BuildContext context) {
    const colors = [FriendColors.primary, FriendColors.accent, FriendColors.green];
    return Center(
      child: Semantics(
        label: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
        child: SizedBox(
          height: widget.size * 2.2,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 3; i++)
                  Transform.translate(
                    offset: Offset(0, -widget.size * math.max(0, math.sin((_c.value - i * 0.14) * math.pi * 2))),
                    child: Container(
                      width: widget.size,
                      height: widget.size,
                      margin: EdgeInsets.symmetric(horizontal: widget.size * 0.22),
                      decoration: BoxDecoration(color: colors[i], shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A short burst of confetti over the whole screen, for real wins only.
void friendCelebrate(BuildContext context) {
  if (friendReduceMotion(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  HapticFeedback.mediumImpact();
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => _Confetti(onDone: () => entry.remove()));
  overlay.insert(entry);
}

class _Confetti extends StatefulWidget {
  const _Confetti({required this.onDone});
  final VoidCallback onDone;

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: SizedBox.expand(child: CustomPaint(painter: _ConfettiPainter(_c))));
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final time = t.value * 1.7;
    for (var i = 0; i < 70; i++) {
      final fromLeft = i.isEven;
      final angle = (fromLeft ? -1.15 : -math.pi + 1.15) + (rnd.nextDouble() - 0.5) * 0.9;
      final speed = size.height * (0.75 + rnd.nextDouble() * 0.65);
      final x = (fromLeft ? 0 : size.width) + math.cos(angle) * speed * 0.55 * time;
      final y = size.height * 0.72 + math.sin(angle) * speed * time + size.height * 0.85 * time * time;
      final spin = rnd.nextDouble() * 6 + time * (4 + rnd.nextDouble() * 8);
      final w = 7 + rnd.nextDouble() * 6;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(spin)
        ..drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.6), const Radius.circular(2)),
          Paint()..color = FriendColors.vivid[i % FriendColors.vivid.length].withValues(alpha: (1.6 - t.value * 1.6).clamp(0, 1)),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}

// ─── Choices ────────────────────────────────────────────────────────────────

/// Two to four choices in one track; the chosen one is a raised tile.
class FriendSegmented extends StatelessWidget {
  const FriendSegmented({super.key, required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(color: FriendColors.recessed, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: FriendChunky(
                onTap: () => onChanged(i),
                raised: i == index,
                selected: i == index,
                radius: 15,
                lip: 3,
                color: i == index ? FriendColors.surface : Colors.transparent,
                border: i == index ? FriendColors.borderStrong : null,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: i == index ? FriendColors.primary : FriendColors.textSecondary,
                      ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
