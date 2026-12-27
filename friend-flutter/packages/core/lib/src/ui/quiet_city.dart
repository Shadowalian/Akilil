import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverScrollHeaderStretchConfiguration;
import 'package:flutter/services.dart';

import '../theme/design_tokens.dart';
import 'candy_widgets.dart';
import 'playful.dart';
import 'woven.dart';

/// The light over Addis Ababa. So near the equator the sun rises and sets at
/// about half past six all year, so the clock alone decides it.
enum SkyLight {
  dawn, day, dusk, night;

  static SkyLight of(DateTime t) => switch (t.hour + t.minute / 60) {
        >= 5.5 && < 8 => dawn,
        >= 8 && < 17 => day,
        >= 17 && < 19.25 => dusk,
        _ => night,
      };

  /// Fixes the light, for screenshots and tests.
  @visibleForTesting
  static SkyLight? debugLight;

  static SkyLight now() => debugLight ?? of(DateTime.now());

  /// Sky from the zenith down to the hills. White text is safe on the first.
  List<Color> get sky => switch (this) {
        dawn => const [Color(0xFF4F69BE), Color(0xFFE79A92), Color(0xFFFFD9A8)],
        day => const [Color(0xFF1A66D6), Color(0xFF69B2F5), Color(0xFFCFEAFF)],
        dusk => const [Color(0xFF2B2A72), Color(0xFFD6527A), Color(0xFFFFB45E)],
        night => const [Color(0xFF050B1F), Color(0xFF0D1F4D), Color(0xFF23407F)],
      };

  /// The same light, deep enough for white text from edge to edge.
  LinearGradient get card => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: switch (this) {
          dawn => const [Color(0xFF4A64BE), Color(0xFF9A5689)],
          day => const [Color(0xFF1A66D6), Color(0xFF0B4AA8)],
          dusk => const [Color(0xFF2B2A72), Color(0xFFA33A72)],
          night => const [Color(0xFF0A1535), Color(0xFF1F3F86)],
        },
      );

  Color get disc => switch (this) {
        dawn => const Color(0xFFFFE3B0),
        day => const Color(0xFFFFF3CC),
        dusk => const Color(0xFFFFCF70),
        night => const Color(0xFFF2F5FF),
      };

  /// Where the sun or moon stands on the picture.
  Offset get discAt => switch (this) {
        dawn => const Offset(0.87, 0.29),
        day => const Offset(0.86, 0.25),
        dusk => const Offset(0.47, 0.29),
        night => const Offset(0.86, 0.24),
      };

  Color get _cloud => switch (this) {
        dawn => const Color(0x73FFE9DC),
        day => const Color(0xB3FFFFFF),
        dusk => const Color(0x40FFC2B8),
        night => const Color(0x00000000),
      };
}

class _Pictures {
  const _Pictures(this.far, this.near, this.lantern, this.wide);
  final ui.Image far, near, lantern;
  final bool wide;

  static final _cache = <(SkyLight, bool), Future<_Pictures>>{};

  /// Already decoded, so a second scene shows on its first frame.
  static final ready = <(SkyLight, bool), _Pictures>{};

  static Future<ui.Image> _load(String name) async {
    final data = await rootBundle.load('packages/core/assets/scene/$name.webp');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static Future<_Pictures> of((SkyLight, bool) key) => _cache[key] ??= () async {
        final (light, wide) = key;
        final name = wide ? '${light.name}_wide' : light.name;
        final i = await Future.wait([_load('far_$name'), _load('near_$name'), _load('lantern')]);
        return ready[key] = _Pictures(i[0], i[1], i[2], wide);
      }();
}

/// The quiet side of the city: a church garden by the lake, two chairs and
/// coffee, and Addis Ababa across the water in the light of the hour.
///
/// [lanterns] (up to seven) float on the lake. [breath] moves the sun or moon
/// from behind the towers (0) to high in the sky (1).
/// The art is rendered by tools/art3d in the repository.
class QuietCity extends StatefulWidget {
  const QuietCity({super.key, this.light, this.lanterns = 0, this.breath, this.scroll = 0, this.calm = 0});

  final SkyLight? light;
  final int lanterns;
  final Animation<double>? breath;

  /// How far the page has scrolled; the city follows more slowly.
  final double scroll;

  /// The sky stays deep enough for white words down to this height.
  final double calm;

  static const maxLanterns = 7;

  @override
  State<QuietCity> createState() => _QuietCityState();
}

class _QuietCityState extends State<QuietCity> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController.unbounded(vsync: this);
  late SkyLight _light = widget.light ?? SkyLight.now();
  Timer? _minute;
  _Pictures? _pictures;
  bool _wide = false;

  @override
  void initState() {
    super.initState();
    if (widget.light == null) {
      _minute = Timer.periodic(const Duration(minutes: 1), (_) => _change(SkyLight.now()));
    }
  }

  void _change(SkyLight to) {
    if (to == _light) return;
    setState(() => _light = to);
    _load();
  }

  Future<void> _load() async {
    final key = (_light, _wide);
    _pictures = _Pictures.ready[key];
    if (_pictures != null) return;
    try {
      final p = await _Pictures.of(key);
      if (mounted && key == (_light, _wide)) setState(() => _pictures = p);
    } catch (_) {
      _Pictures._cache.remove(key); // the sky alone still makes a background
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Tablets and browsers get the picture with more town at the sides.
    final wide = MediaQuery.sizeOf(context).width >= 700;
    if (_pictures == null || wide != _wide) {
      _wide = wide;
      _load();
    }
    if (friendReduceMotion(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      // Seconds since the scene opened.
      _clock.animateTo(_clock.value + 36000, duration: const Duration(seconds: 36000));
    }
  }

  @override
  void didUpdateWidget(QuietCity old) {
    super.didUpdateWidget(old);
    if (widget.light != null) _change(widget.light!);
  }

  @override
  void dispose() {
    _minute?.cancel();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _ScenePainter(
              light: _light,
              pictures: _pictures,
              clock: _clock,
              breath: widget.breath,
              lanterns: widget.lanterns.clamp(0, QuietCity.maxLanterns),
              scroll: widget.scroll,
              calm: widget.calm,
              wide: _wide,
              still: friendReduceMotion(context),
            ),
          ),
        ),
      );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.light,
    required this.pictures,
    required this.clock,
    required this.breath,
    required this.lanterns,
    required this.scroll,
    required this.calm,
    required this.wide,
    required this.still,
  }) : super(repaint: Listenable.merge([clock, breath]));

  final SkyLight light;
  final _Pictures? pictures;
  final Animation<double> clock;
  final Animation<double>? breath;
  final int lanterns;
  final double scroll, calm;
  final bool wide, still;

  // Printed by tools/art3d/render.py: x, y and the width of one metre, all as
  // fractions of the picture. Nearest the city first, so nearer ones overlap.
  static const _narrow = 1170 / 1080;
  static const _hills = 0.40;
  static const _water = [
    Offset(0.4245, 0.7656), Offset(0.5481, 0.7733), Offset(0.4768, 0.7854), Offset(0.6305, 0.8034),
    Offset(0.5991, 0.8256), Offset(0.6926, 0.8312), Offset(0.5412, 0.8438),
  ];
  static const _waterScale = [0.0622, 0.0639, 0.0661, 0.0697, 0.0739, 0.0751, 0.0772];
  static const _steam = Offset(0.6048, 0.8492);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    final t = clock.value;
    // The wide picture has the same height of view, so only x differs.
    final aspect = wide ? 2160 / 900 : _narrow;
    final h = size.width / aspect, w = h * _narrow;
    // Wide, short boxes lose some garden as well as sky.
    final spill = math.max(0.0, h - size.height) * 0.22;
    final frame = Rect.fromLTWH((size.width - w) / 2, size.height - h + spill, w, h);
    final far = frame.translate(0, scroll * 0.28), near = frame.translate(0, scroll * 0.10);
    Offset on(Rect r, Offset f) => Offset(r.left + f.dx * r.width, r.top + f.dy * r.height);

    // Sky, measured down to the hills so it looks right at any height.
    final hills = math.max(far.top + _hills * h, 1.0);
    final deep = (calm / hills).clamp(0.2, 0.85);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, hills),
          [light.sky[0], Color.lerp(light.sky[0], light.sky[1], 0.3)!, light.sky[1], light.sky[2]],
          [0, deep, deep + (1 - deep) * 0.5, 1],
        ),
    );
    if (light == SkyLight.night) _stars(canvas, Size(size.width, hills), t);
    // On short screens the sun sinks to the hills to stay clear of the words.
    final rest = on(far, light.discAt);
    _disc(canvas, breath == null ? Offset(rest.dx, math.max(rest.dy, calm)) : rest, w, h);
    if (light != SkyLight.night) _clouds(canvas, far, t);

    final p = pictures;
    if (p == null) return;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    void draw(ui.Image i, Rect r) =>
        canvas.drawImageRect(i, Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()), r, paint);

    // Fractions refer to the narrow frame; the wide picture spreads past it.
    Rect spread(Rect r) => p.wide ? Rect.fromCenter(center: r.center, width: r.height * 2160 / 900, height: r.height) : r;
    draw(p.far, spread(far));
    _glints(canvas, far, t);
    if (light != SkyLight.night) _birds(canvas, far, t);
    for (var i = 0; i < _water.length; i++) {
      // Fill from the middle of the lake outwards.
      const order = [4, 2, 0, 3, 5, 6, 1];
      if (order[i] >= lanterns) continue;
      final appear = still ? 1.0 : Curves.easeOutBack.transform(((t - 0.5 - order[i] * 0.35) / 0.6).clamp(0.0, 1.0));
      if (appear <= 0) continue;
      _lantern(canvas, p.lantern, on(far, _water[i]), _waterScale[i] * w * 0.5 * appear, t + i * 1.7);
    }
    draw(p.near, spread(near));
    _coffee(canvas, on(near, _steam), w, t);
  }

  void _stars(Canvas canvas, Size sky, double t) {
    final rnd = math.Random(4);
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final at = Offset(rnd.nextDouble() * sky.width, rnd.nextDouble() * sky.height * 0.92);
      final twinkle = 0.55 + 0.45 * math.sin(t * (0.6 + rnd.nextDouble()) + i);
      canvas.drawCircle(at, 0.5 + rnd.nextDouble() * 0.8, paint..color = Colors.white.withValues(alpha: 0.25 + 0.6 * twinkle));
    }
  }

  void _disc(Canvas canvas, Offset rest, double w, double h) {
    final b = breath?.value;
    // Breathing: the light climbs from behind the towers as the chest fills.
    final at = b == null ? rest : Offset(rest.dx - w * light.discAt.dx + w * 0.5, rest.dy + ui.lerpDouble(h * 0.20, -h * 0.08, b)! + (light.discAt.dy < 0.2 ? h * 0.06 : 0));
    final r = w * (light == SkyLight.night ? 0.045 : 0.06) * (b == null ? 1 : 1.3 + 0.7 * b);
    final glow = r * (b == null ? 3.2 : 2.6 + b);
    canvas
      ..drawCircle(
        at,
        glow,
        Paint()
          ..shader = ui.Gradient.radial(at, glow, [
            light.disc.withValues(alpha: b == null ? 0.38 : 0.3 + 0.3 * b),
            light.disc.withValues(alpha: 0),
          ]),
      )
      ..drawCircle(at, r, Paint()..color = light.disc);
  }

  void _clouds(Canvas canvas, Rect f, double t) {
    final paint = Paint()..color = light._cloud;
    for (final (x0, y, k, v) in const [(0.10, 0.27, 0.78, 0.0050), (0.62, 0.315, 0.62, 0.0034), (1.06, 0.24, 0.7, 0.0042)]) {
      final x = (x0 + v * t + 0.2) % 1.4 - 0.2;
      final s = f.width * 0.05 * k;
      final o = Offset(f.left + x * f.width, math.max(f.top + y * f.height, calm));
      final shape = Path()
        ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx - s * 1.9, o.dy - s * 0.3, s * 3.8, s * 0.75), Radius.circular(s)));
      var cloud = shape;
      for (final (dx, dy, r) in const [(-0.7, -0.25, 0.62), (0.25, -0.5, 0.85), (1.0, -0.12, 0.5)]) {
        cloud = Path.combine(
          PathOperation.union,
          cloud,
          Path()..addOval(Rect.fromCircle(center: o + Offset(dx * s, dy * s), radius: r * s)),
        );
      }
      canvas.drawPath(cloud, paint);
    }
  }

  void _birds(Canvas canvas, Rect f, double t) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.2, f.width * 0.0036)
      ..color = (light == SkyLight.day ? FriendColors.ink : const Color(0xFF2B2A72)).withValues(alpha: 0.7);
    final x = (t * 0.022 + 0.18) % 1.5 - 0.2;
    for (final (dx, dy, phase) in const [(0.0, 0.0, 0.0), (-0.045, 0.022, 0.9), (-0.052, -0.02, 1.7)]) {
      final o = Offset(f.left + (x + dx) * f.width, f.top + (0.35 + dy + 0.008 * math.sin(t * 0.7 + phase)) * f.height);
      final s = f.width * 0.016, flap = s * (0.25 + 0.5 * math.sin(t * 6 + phase));
      canvas.drawPath(
        Path()
          ..moveTo(o.dx - s, o.dy - flap)
          ..quadraticBezierTo(o.dx - s * 0.4, o.dy - s * 0.25, o.dx, o.dy)
          ..quadraticBezierTo(o.dx + s * 0.4, o.dy - s * 0.25, o.dx + s, o.dy - flap),
        paint,
      );
    }
  }

  void _glints(Canvas canvas, Rect f, double t) {
    final rnd = math.Random(9);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 26; i++) {
      final y = 0.758 + rnd.nextDouble() * 0.115;
      final x = 0.36 + rnd.nextDouble() * 0.64;
      final on = math.sin(t * (0.5 + rnd.nextDouble() * 0.7) + i * 2.1);
      if (on <= 0) continue;
      final len = f.width * (0.006 + (y - 0.75) * 0.12);
      final o = Offset(f.left + x * f.width + 3 * math.sin(t * 0.4 + i), f.top + y * f.height);
      canvas.drawLine(
        o,
        o.translate(len, 0),
        paint
          ..strokeWidth = math.max(1, f.width * 0.003)
          ..color = light.disc.withValues(alpha: 0.5 * on),
      );
    }
  }

  void _lantern(Canvas canvas, ui.Image image, Offset at, double w, double t) {
    final h = w * image.height / image.width;
    final base = at.translate(2 * math.sin(t * 0.5), 1.2 * math.sin(t * 1.3));
    final lit = light == SkyLight.day ? 0.35 : 0.8 + 0.12 * math.sin(t * 3.1);
    const flame = Color(0xFFFFB13B);
    final heart = base.translate(0, -h * 0.5);
    canvas.drawCircle(
      heart,
      w * 1.9,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(heart, w * 1.9, [flame.withValues(alpha: 0.55 * lit), flame.withValues(alpha: 0)]),
    );
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    // Its reflection, then the lantern.
    canvas
      ..save()
      ..translate(base.dx, base.dy)
      ..scale(1, -0.8)
      ..drawImageRect(image, src, Rect.fromLTWH(-w / 2, -h, w, h), Paint()..color = Color.fromRGBO(0, 0, 0, 0.35))
      ..restore()
      ..drawImageRect(image, src, Rect.fromLTWH(base.dx - w / 2, base.dy - h, w, h), Paint()..filterQuality = FilterQuality.medium);
  }

  void _coffee(Canvas canvas, Offset at, double w, double t) {
    for (var i = 0; i < 3; i++) {
      final k = still ? 0.4 : (t * 0.28 + i / 3) % 1;
      final o = at.translate(w * 0.008 * math.sin(t * 1.1 + i * 2 + k * 3), -k * w * 0.075);
      canvas.drawCircle(
        o,
        w * (0.005 + 0.010 * k),
        Paint()
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.005)
          ..color = Colors.white.withValues(alpha: 0.5 * math.sin(k * math.pi)),
      );
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.light != light ||
      old.pictures != pictures ||
      old.lanterns != lanterns ||
      old.scroll != scroll ||
      old.calm != calm ||
      old.wide != wide ||
      old.breath != breath ||
      old.still != still;
}

/// The scene across the top of an account screen, with [bar] on its sky and a
/// woven hem below. It folds away while the keyboard is open.
class FriendSceneHeader extends StatelessWidget {
  const FriendSceneHeader({super.key, required this.bar, this.light});

  final Widget bar;
  final SkyLight? light;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top;
    final typing = media.viewInsets.bottom > 0;
    final height = top + (typing ? 68 : (media.size.height * 0.29).clamp(140.0, 260.0));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: friendReduceMotion(context) ? Duration.zero : const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            height: height,
            child: Stack(
              children: [
                Positioned.fill(child: QuietCity(light: light)),
                Positioned(left: 0, right: 0, top: 0, height: top + 100, child: _SkyVeil(light ?? SkyLight.now())),
                Positioned(left: FriendLayout.horizontal, right: FriendLayout.horizontal, top: top + 12, child: bar),
              ],
            ),
          ),
          const WovenBand(),
        ],
      ),
    );
  }
}

/// Deep sky fading downwards, behind a bar that sits over the skyline.
class _SkyVeil extends StatelessWidget {
  const _SkyVeil(this.light);
  final SkyLight light;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [light.sky[0], light.sky[0].withValues(alpha: 0.82), light.sky[0].withValues(alpha: 0)],
              stops: const [0, 0.6, 1],
            ),
          ),
        ),
      );
}

/// A card in the light of a particular hour. A session at seven in the
/// evening looks like seven in the evening.
class FriendSkyCard extends StatelessWidget {
  const FriendSkyCard({super.key, required this.time, required this.child, this.padding = const EdgeInsets.all(18)});

  final DateTime time;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final light = SkyLight.of(time);
    return FriendChunky(
      gradient: light.card,
      border: null,
      raised: true,
      lip: 5,
      radius: FriendRadii.xl,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(FriendRadii.xl),
        child: CustomPaint(
          painter: _SkyCardPainter(light),
          child: Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white),
              child: IconTheme.merge(data: const IconThemeData(color: Colors.white), child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkyCardPainter extends CustomPainter {
  const _SkyCardPainter(this.light);
  final SkyLight light;

  @override
  void paint(Canvas canvas, Size size) {
    final at = Offset(size.width - 34, light == SkyLight.dusk || light == SkyLight.dawn ? 46 : 30);
    canvas
      ..drawCircle(at, 74, Paint()..color = light.disc.withValues(alpha: 0.10))
      ..drawCircle(at, 46, Paint()..color = light.disc.withValues(alpha: 0.14))
      ..drawCircle(at, 24, Paint()..color = light.disc.withValues(alpha: 0.92));
    if (light == SkyLight.night) {
      final rnd = math.Random(6);
      for (var i = 0; i < 26; i++) {
        canvas.drawCircle(
          Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height * 0.6),
          0.6 + rnd.nextDouble() * 0.7,
          Paint()..color = Colors.white.withValues(alpha: 0.5),
        );
      }
    }
    // The hills around the city.
    final w = size.width, h = size.height;
    for (final (a, b, c) in const [(0.62, 0.50, 0.66), (0.80, 0.70, 0.60)]) {
      canvas.drawPath(
        Path()
          ..moveTo(0, h * a)
          ..quadraticBezierTo(w * 0.22, h * (b - 0.12), w * 0.48, h * b + 14)
          ..quadraticBezierTo(w * 0.76, h * (c - 0.14), w, h * c)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = const Color(0xFF050B1F).withValues(alpha: 0.10),
      );
    }
  }

  @override
  bool shouldRepaint(_SkyCardPainter old) => old.light != light;
}

/// The scene at the top of a home page. It scrolls away under the page, and
/// leaves [bar] on a strip of sky so the status bar is always readable.
class FriendSceneSliver extends StatelessWidget {
  const FriendSceneSliver({super.key, required this.height, this.child, this.words = 0, this.bar, this.barHeight = 0, this.lanterns = 0});

  /// Height below the status bar when fully open.
  final double height;

  /// Words on the sky, below [bar], and how tall they are.
  final Widget? child;
  final double words;
  final Widget? bar;
  final double barHeight;
  final int lanterns;

  @override
  Widget build(BuildContext context) => SliverPersistentHeader(
        pinned: true,
        delegate: _SceneDelegate(this, MediaQuery.paddingOf(context).top),
      );
}

class _SceneDelegate extends SliverPersistentHeaderDelegate {
  _SceneDelegate(this.sliver, this.top);

  final FriendSceneSliver sliver;
  final double top;

  static const _hem = 18.0;

  @override
  double get minExtent => top + sliver.barHeight + _hem;
  @override
  double get maxExtent => math.max(minExtent, top + sliver.height);
  @override
  OverScrollHeaderStretchConfiguration get stretchConfiguration => OverScrollHeaderStretchConfiguration();

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    final gone = maxExtent == minExtent ? 1.0 : (shrink / (maxExtent - minExtent)).clamp(0.0, 1.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: LayoutBuilder(
        builder: (context, box) => ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: 0, right: 0, top: -shrink, height: math.max(maxExtent, box.maxHeight + shrink) - _hem,
                child: QuietCity(lanterns: sliver.lanterns, scroll: shrink, calm: top + sliver.barHeight + sliver.words),
              ),
              if (sliver.bar != null)
                Positioned(left: 0, right: 0, top: 0, height: top + sliver.barHeight + 40, child: _SkyVeil(SkyLight.now())),
              if (sliver.child != null)
                Positioned(
                  left: FriendLayout.horizontal, right: FriendLayout.horizontal, top: top + sliver.barHeight - shrink,
                  child: Opacity(opacity: (1 - gone * 1.6).clamp(0.0, 1.0), child: sliver.child),
                ),
              Positioned(
                left: 0, right: 0, top: 0, height: minExtent - _hem,
                child: IgnorePointer(child: ColoredBox(color: SkyLight.now().sky[0].withValues(alpha: Curves.easeInCubic.transform(gone)))),
              ),
              if (sliver.bar != null)
                Positioned(left: FriendLayout.horizontal, right: FriendLayout.horizontal, top: top, height: sliver.barHeight, child: sliver.bar!),
              const Positioned(left: 0, right: 0, bottom: 0, child: WovenBand(height: _hem)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_SceneDelegate old) => true;
}

/// Page content under a [FriendSceneSliver], capped at a readable width.
class FriendSliverContent extends StatelessWidget {
  const FriendSliverContent({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
        child: FriendContentWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(FriendLayout.horizontal, 24, FriendLayout.horizontal, 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      );
}

/// Behind a locked app: the scene, with [child] on a sheet at the bottom.
class FriendSceneLock extends StatelessWidget {
  const FriendSceneLock({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const Expanded(child: SizedBox(width: double.infinity, child: QuietCity())),
                    const WovenBand(),
                    ColoredBox(
                      color: FriendColors.background,
                      child: SafeArea(
                        top: false,
                        child: Center(
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Padding(padding: const EdgeInsets.fromLTRB(28, 24, 28, 12), child: child),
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
      );
}
