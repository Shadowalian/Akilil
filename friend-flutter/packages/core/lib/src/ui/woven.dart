import 'package:flutter/material.dart';

import '../theme/design_tokens.dart';

/// Cloth in the manner of tibeb, the woven border of Ethiopian cotton dress:
/// a running zigzag with a cross in every fold.
///
/// It doubles as the progress bar: cloth is woven up to [progress], and only
/// the bare warp threads are left beyond it.
class WovenBand extends StatelessWidget {
  const WovenBand({super.key, this.height = 18, this.progress = 1, this.ground = FriendColors.primary, this.warp});

  final double height;
  final double progress;
  final Color ground;

  /// Colour of the threads still to be woven.
  final Color? warp;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size(double.infinity, height),
            painter: _WovenPainter(progress, ground, warp ?? FriendColors.borderStrong),
          ),
        ),
      );
}

class _WovenPainter extends CustomPainter {
  const _WovenPainter(this.progress, this.ground, this.warp);

  final double progress;
  final Color ground, warp;

  static const _rows = 11, _repeat = 20;
  static const _sun = FriendColors.accent, _white = Color(0xFFFFFFFF), _bloom = Color(0xFFB9A2F2);

  /// The thread at a stitch, or null where the ground shows.
  static Color? _stitch(int col, int row) {
    final r = row - 5; // -5 … 5
    final c = (col % _repeat - 10).abs(); // 0 at a fold, 10 half way
    if (r.abs() == 5) return col % 4 < 2 ? _sun : null;
    final ridge = c - 5; // the zigzag's height here, -5 … 5
    final d = (r - ridge * 0.8).abs();
    if (d < 0.6) return _white;
    if (d < 1.6) return _sun;
    // A small cross in the hollow on each side.
    bool cross(int dc, int dr) => (dc == 0 && dr.abs() <= 1) || (dr == 0 && dc.abs() <= 1);
    if (cross(c, r - 1)) return _bloom;
    if (cross(10 - c, r + 1)) return _bloom;
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height / _rows, woven = size.width * progress.clamp(0.0, 1.0);
    if (woven < size.width) {
      final thread = Paint()
        ..color = warp
        ..strokeWidth = s * 0.35;
      for (var r = 1; r < _rows; r += 2) {
        canvas.drawLine(Offset(woven, (r + 0.5) * s), Offset(size.width, (r + 0.5) * s), thread);
      }
    }
    if (woven <= 0) return;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, woven, size.height))
      ..drawRect(Offset.zero & size, Paint()..color = ground);
    final paint = Paint();
    final gap = s * 0.08;
    for (var c = 0; c * s < woven; c++) {
      for (var r = 0; r < _rows; r++) {
        final color = _stitch(c, r);
        if (color == null) continue;
        // Every other stitch catches less light, like thread.
        paint.color = (c + r).isEven ? color : Color.lerp(color, const Color(0xFF000000), 0.1)!;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(c * s + gap, r * s + gap, s - gap * 2, s - gap * 2), Radius.circular(s * 0.25)),
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WovenPainter old) => old.progress != progress || old.ground != ground || old.warp != warp;
}
