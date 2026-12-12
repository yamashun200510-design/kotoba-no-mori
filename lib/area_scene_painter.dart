import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'stage_areas.dart';
import 'stage_layout.dart';

/// Painted landscape used while an area's illustration is being prepared.
/// Everything is drawn in code (no external art) and the trail it draws is
/// the exact road the stage markers sit on.
class AreaScenePainter extends CustomPainter {
  final ForestArea area;
  final AreaLayout layout;
  final AreaPalette palette;

  /// When the area's scenery image is shown underneath, only the road (and,
  /// in riverside areas, the river it crosses) is drawn here.
  final bool roadOnly;

  /// Draws only the bushes that sit across the top edge of the area-1
  /// illustration, so the painted ground and the picture overlap softly.
  final bool seamOnly;
  AreaScenePainter(
    this.area,
    this.layout, {
    this.roadOnly = false,
    this.seamOnly = false,
  }) : palette = paletteFor(area);

  /// The painted part ends where the original illustration (area 1) begins.
  double get _paintedBottom => layout.height - layout.legacyHeight;

  /// Distance from [p] to the road (the trail is densely sampled).
  double _distanceToRoad(Offset p) {
    var best = double.infinity;
    final trail = layout.trail;
    for (var i = 0; i < trail.length; i += 2) {
      final d = (trail[i] - p).distanceSquared;
      if (d < best) best = d;
    }
    return math.sqrt(best);
  }

  bool get _riverside => area.road == RoadStyle.riverside;

  /// The river of riverside areas runs down the middle, between the banks
  /// the road follows.
  double _riverX(double y, double w) => riverCenterX(area, y, w);
  static const _riverHalfWidth = riverHalfWidthFraction;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, bottom = _paintedBottom;
    final rng = math.Random(area.number * 7919);
    final fill = Paint()..isAntiAlias = true;

    if (seamOnly) {
      if (layout.legacyHeight > 0) {
        _seamGrove(canvas, w, bottom, rows: const [12.0, -8.0]);
      }
      return;
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, bottom));
    if (roadOnly) {
      // The river stays app-drawn so the bridges always line up with it.
      if (_riverside) _river(canvas, w, bottom);
      _trail(canvas);
      canvas.restore();
      return;
    }
    // Ground with soft lighter bands so long maps do not look flat.
    fill.shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [palette.ground, palette.groundShade, palette.ground],
      stops: const [0, .5, 1],
      tileMode: TileMode.mirror,
    ).createShader(Rect.fromLTWH(0, 0, w, 900));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, bottom), fill);
    fill.shader = null;

    if (!area.theme.isSpecial) {
      _groundTexture(canvas, w, bottom, math.Random(area.number * 104729));
    }
    _sky(canvas, w);
    if (_riverside) _river(canvas, w, bottom);
    if (area.theme == AreaTheme.seaside) _sea(canvas, w, bottom);
    _motifs(canvas, w, bottom, rng);
    if (!area.theme.isSpecial) {
      _roadside(canvas, w, bottom, math.Random(area.number * 15485863));
    }
    if (layout.legacyHeight > 0) _seamGrove(canvas, w, bottom);
    _trail(canvas);
    if (area.season == AreaSeason.winter) _snowfall(canvas, w, bottom, rng);
    _sparkles(canvas, w, bottom, rng);
    if (area.season == AreaSeason.autumn) _leaves(canvas, w, bottom, rng);
    canvas.restore();
  }

  void _sky(Canvas canvas, double w) {
    const h = 210.0;
    final paint = Paint();
    paint.shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [palette.skyTop, palette.skyBottom, palette.ground],
      stops: const [0, .75, 1],
    ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), paint);
    paint.shader = null;
    if (area.theme.isSpecial) {
      _specialSky(canvas, w, h);
      return;
    }

    // Sun, moon or a pale winter sun.
    final glow = switch (area.season) {
      AreaSeason.dusk => const Color(0xFFFF8A4C),
      AreaSeason.winter => const Color(0xFFFFFBEA),
      _ => const Color(0xFFFFF1A8),
    };
    final moon =
        area.theme == AreaTheme.river && area.season == AreaSeason.autumn;
    paint.color = moon ? const Color(0xFFFFF6CF) : glow;
    canvas.drawCircle(Offset(w * .78, 62), moon ? 22 : 28, paint);

    // Clouds.
    paint.color = Colors.white.withValues(
      alpha: area.season == AreaSeason.dusk ? .5 : .85,
    );
    for (final c in [Offset(w * .22, 48), Offset(w * .5, 84)]) {
      canvas.drawOval(Rect.fromCenter(center: c, width: 74, height: 24), paint);
      canvas.drawOval(
        Rect.fromCenter(center: c.translate(18, -9), width: 44, height: 24),
        paint,
      );
    }

    if (area.theme == AreaTheme.mountain && area.season == AreaSeason.summer) {
      // A towering summer thunderhead (入道雲) rising behind the peaks.
      final base = Offset(w * .36, h - 66);
      const puffs = [
        (-62.0, 16.0, 30.0),
        (62.0, 14.0, 32.0),
        (-36.0, -8.0, 38.0),
        (36.0, -10.0, 40.0),
        (0.0, -34.0, 46.0),
        (-24.0, -72.0, 36.0),
        (24.0, -80.0, 34.0),
        (0.0, -112.0, 30.0),
      ];
      final shade = Paint()..color = const Color(0xFFDCE6EE);
      final cloud = Paint()..color = Colors.white;
      for (final (dx, dy, r) in puffs) {
        canvas.drawCircle(base.translate(dx + 4, dy + 6), r, shade);
      }
      for (final (dx, dy, r) in puffs) {
        canvas.drawCircle(base.translate(dx, dy), r, cloud);
      }
    }

    // Horizon silhouettes.
    final far = Paint()
      ..color = Color.lerp(palette.skyBottom, palette.foliageShade, .55)!;
    final path = Path()..moveTo(0, h - 30);
    switch (area.theme) {
      case AreaTheme.mountain || AreaTheme.snowfield:
        path
          ..lineTo(w * .18, h - 92)
          ..lineTo(w * .34, h - 46)
          ..lineTo(w * .55, h - 118)
          ..lineTo(w * .78, h - 52)
          ..lineTo(w * .92, h - 84)
          ..lineTo(w, h - 60);
      case AreaTheme.seaside:
        path.lineTo(w, h - 30);
      default:
        path
          ..quadraticBezierTo(w * .25, h - 70, w * .5, h - 40)
          ..quadraticBezierTo(w * .75, h - 12, w, h - 50);
    }
    path
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(path, far);
    if (area.theme == AreaTheme.mountain ||
        area.theme == AreaTheme.snowfield ||
        area.season == AreaSeason.winter) {
      // Snowy peaks.
      final snow = Paint()..color = Colors.white.withValues(alpha: .9);
      canvas.drawPath(
        Path()
          ..moveTo(w * .55, h - 118)
          ..lineTo(w * .50, h - 100)
          ..lineTo(w * .60, h - 100)
          ..close(),
        snow,
      );
    }
    if (area.theme == AreaTheme.seaside) {
      canvas.drawRect(
        Rect.fromLTWH(0, h - 30, w, 30),
        Paint()..color = const Color(0xFF6CB7DA),
      );
    }
  }

  void _river(Canvas canvas, double w, double bottom) {
    // A river down the middle; the road follows one bank and crosses it on
    // bridges (drawn with the road).
    final path = Path();
    var first = true;
    for (var y = 200.0; y <= bottom; y += 6) {
      final x = _riverX(y, w);
      if (first) {
        path.moveTo(x, y);
        first = false;
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * _riverHalfWidth * 2
        ..strokeCap = StrokeCap.round
        ..color = area.theme == AreaTheme.heaven
            ? const Color(0xFFCFE6FF)
            : area.season == AreaSeason.winter
            ? const Color(0xFFA9C7D9)
            : const Color(0xFF79BEDF),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white.withValues(alpha: .45),
    );
  }

  void _sea(Canvas canvas, double w, double bottom) {
    final rect = Rect.fromLTWH(0, 210, w * .26, bottom - 210);
    canvas.drawRect(
      rect,
      Paint()
        ..color = area.season == AreaSeason.winter
            ? const Color(0xFF7FA7C2)
            : const Color(0xFF5DB2D8),
    );
    final wave = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Colors.white.withValues(alpha: .7);
    for (var y = 240.0; y < bottom; y += 46) {
      for (var x = 10.0; x < w * .24; x += 34) {
        canvas.drawArc(
          Rect.fromLTWH(x, y + (x % 3) * 6, 22, 12),
          math.pi,
          math.pi,
          false,
          wave,
        );
      }
    }
    // Foam line along the beach.
    canvas.drawRect(
      Rect.fromLTWH(w * .26 - 4, 210, 8, bottom - 210),
      Paint()..color = Colors.white.withValues(alpha: .8),
    );
  }

  void _motifs(Canvas canvas, double w, double bottom, math.Random rng) {
    final minX = area.theme == AreaTheme.seaside ? w * .30 : 18.0;
    for (var y = 240.0; y < bottom - 20; y += 46) {
      for (var n = 0; n < 3; n++) {
        final p = Offset(
          minX + rng.nextDouble() * (w - 18 - minX),
          y + rng.nextDouble() * 30,
        );
        // Trees and houses grow upward from [p], so keep their tops off the
        // road and the stage markers too, not just their base.
        if (_distanceToRoad(p) < 52 ||
            _distanceToRoad(p.translate(0, -30)) < 46) {
          continue;
        }
        if (_riverside && (p.dx - _riverX(p.dy, w)).abs() < w * .17) continue;
        if (area.road == RoadStyle.weave && rng.nextDouble() < .3) {
          _obstacle(canvas, p, rng);
        } else {
          _motif(canvas, p, rng);
        }
      }
    }
  }

  /// Houses, rocks and ponds the weaving road threads between.
  void _obstacle(Canvas canvas, Offset p, math.Random rng) {
    final paint = Paint()..isAntiAlias = true;
    if (area.theme.isSpecial) {
      _specialMotif(canvas, p, rng, large: true);
      return;
    }
    switch (rng.nextInt(3)) {
      case 0:
        // A small farmhouse.
        paint.color = const Color(0xFFEDE0C8);
        canvas.drawRect(
          Rect.fromCenter(center: p, width: 30, height: 20),
          paint,
        );
        paint.color = area.season == AreaSeason.winter
            ? Colors.white
            : const Color(0xFF8C5A3C);
        canvas.drawPath(
          Path()
            ..moveTo(p.dx - 20, p.dy - 9)
            ..lineTo(p.dx, p.dy - 24)
            ..lineTo(p.dx + 20, p.dy - 9)
            ..close(),
          paint,
        );
        paint.color = const Color(0xFF6B4A33);
        canvas.drawRect(Rect.fromLTWH(p.dx - 4, p.dy - 2, 8, 12), paint);
      case 1:
        // Rocks.
        paint.color = const Color(0xFFA8A69C);
        canvas.drawOval(
          Rect.fromCenter(center: p, width: 30, height: 20),
          paint,
        );
        paint.color = const Color(0xFFC9C7BD);
        canvas.drawOval(
          Rect.fromCenter(center: p.translate(-9, 3), width: 18, height: 12),
          paint,
        );
      default:
        // A little pond.
        paint.color = area.season == AreaSeason.winter
            ? const Color(0xFFC9DCE8)
            : const Color(0xFF7FC3E3);
        canvas.drawOval(
          Rect.fromCenter(center: p, width: 38, height: 20),
          paint,
        );
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: .6);
        canvas.drawArc(
          Rect.fromCenter(center: p, width: 24, height: 10),
          math.pi,
          math.pi * .7,
          false,
          paint,
        );
    }
  }

  void _motif(Canvas canvas, Offset p, math.Random rng) {
    if (area.theme.isSpecial) {
      _specialMotif(canvas, p, rng);
      return;
    }
    final paint = Paint()..isAntiAlias = true;
    final s = .8 + rng.nextDouble() * .5;
    switch (area.theme) {
      case AreaTheme.forest || AreaTheme.hill
          when rng.nextDouble() < (area.theme == AreaTheme.forest ? .7 : .55):
        _tree(canvas, p, s, rng);
      case AreaTheme.mountain:
        _pine(canvas, p, s);
      case AreaTheme.snowfield:
        if (rng.nextBool()) {
          paint.color = Colors.white;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 56 * s, height: 20 * s),
            paint,
          );
          paint.color = palette.groundShade;
          canvas.drawOval(
            Rect.fromCenter(
              center: p.translate(0, 5 * s),
              width: 50 * s,
              height: 8 * s,
            ),
            paint,
          );
        } else {
          _bareTree(canvas, p, s);
        }
      case AreaTheme.paddy:
        final color = switch (area.season) {
          AreaSeason.spring => const Color(0xFF9FCFE0),
          AreaSeason.autumn => const Color(0xFFE6C15A),
          AreaSeason.winter => const Color(0xFFE2DED2),
          _ => const Color(0xFF6DB55A),
        };
        paint.color = color;
        final r = Rect.fromCenter(center: p, width: 50 * s, height: 30 * s);
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(4)),
          paint,
        );
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = palette.groundShade;
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(4)),
          paint,
        );
        if (area.season == AreaSeason.spring ||
            area.season == AreaSeason.summer) {
          paint
            ..style = PaintingStyle.fill
            ..color = const Color(0xFF4E9A52);
          for (var i = 0; i < 6; i++) {
            canvas.drawCircle(
              r.topLeft.translate(
                8 + (i % 3) * 16.0 * s,
                9 + (i ~/ 3) * 12.0 * s,
              ),
              2,
              paint,
            );
          }
        }
      case AreaTheme.seaside:
        if (rng.nextBool()) {
          _pine(canvas, p, s * .9);
        } else {
          paint.color = palette.accent;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 10, height: 7),
            paint,
          );
        }
      case AreaTheme.meadow ||
          AreaTheme.river ||
          AreaTheme.hill ||
          AreaTheme.forest ||
          AreaTheme.onsen ||
          AreaTheme.desert ||
          AreaTheme.deepSea ||
          AreaTheme.sweets ||
          AreaTheme.heaven ||
          AreaTheme.hell ||
          AreaTheme.cyber ||
          AreaTheme.space:
        // Grass tufts with a few flowers.
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = palette.foliageShade;
        for (var i = -2; i <= 2; i++) {
          canvas.drawLine(
            p,
            p.translate(i * 5.0 * s, -16 * s + i.abs() * 3),
            paint,
          );
        }
        if (rng.nextDouble() < .6) {
          final color = rng.nextBool() ? palette.accent : palette.accent2;
          if (area.theme.isSpecial) {
            paint
              ..style = PaintingStyle.fill
              ..color = color;
            canvas.drawCircle(p.translate(10 * s, -14 * s), 4.2 * s, paint);
            canvas.drawCircle(p.translate(-11 * s, -10 * s), 3.4 * s, paint);
          } else {
            _flower(canvas, p.translate(10 * s, -16 * s), 3.4 * s, color);
            _flower(canvas, p.translate(-11 * s, -11 * s), 2.8 * s, color);
          }
        }
    }
  }

  Color get _outline =>
      Color.lerp(palette.foliageShade, const Color(0xFF1E3A22), .45)!;
  Color get _highlight => Color.lerp(palette.foliage, Colors.white, .38)!;

  double _distanceToNode(Offset p) {
    var best = double.infinity;
    for (final n in layout.nodes.values) {
      final d = (n - p).distance;
      if (d < best) best = d;
    }
    return best;
  }

  /// Soft light patches and short grass blades so the ground reads as a
  /// lawn rather than a flat fill, like the illustrated first stages.
  void _groundTexture(Canvas canvas, double w, double bottom, math.Random rng) {
    final patch = Paint()
      ..color = Color.lerp(
        palette.ground,
        Colors.white,
        .35,
      )!.withValues(alpha: .45);
    for (var y = 230.0; y < bottom; y += 120) {
      for (var n = 0; n < 2; n++) {
        final c = Offset(rng.nextDouble() * w, y + rng.nextDouble() * 90);
        canvas.drawOval(
          Rect.fromCenter(
            center: c,
            width: 90 + rng.nextDouble() * 90,
            height: 30 + rng.nextDouble() * 24,
          ),
          patch,
        );
      }
    }
    final blade = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(
        palette.groundShade,
        palette.foliageShade,
        .45,
      )!.withValues(alpha: .7);
    for (var y = 226.0; y < bottom; y += 16) {
      for (var n = 0; n < 3; n++) {
        final p = Offset(rng.nextDouble() * w, y + rng.nextDouble() * 12);
        if (_distanceToRoad(p) < 24) continue;
        canvas.drawLine(p, p.translate(-2.5, -6), blade);
        canvas.drawLine(p, p.translate(2.5, -7), blade);
      }
    }
  }

  /// Bushes, flowers and short fences along both edges of the road, as in
  /// the illustration under stages 1-10.
  void _roadside(Canvas canvas, double w, double bottom, math.Random rng) {
    final trail = layout.trail;
    if (trail.length < 3) return;
    final snowy = area.season == AreaSeason.winter;
    final fences =
        !snowy &&
        (area.theme == AreaTheme.forest ||
            area.theme == AreaTheme.hill ||
            area.theme == AreaTheme.meadow ||
            area.theme == AreaTheme.paddy);
    var since = 0.0;
    var side = 1.0;
    for (var i = 1; i < trail.length - 1; i++) {
      since += (trail[i] - trail[i - 1]).distance;
      if (since < 34) continue;
      since = 0;
      final p = trail[i];
      if (p.dy < 236 || p.dy > bottom - 10) continue;
      final d = trail[i + 1] - trail[i - 1];
      final len = d.distance;
      if (len == 0) continue;
      final normal = Offset(-d.dy / len, d.dx / len);
      side = rng.nextDouble() < .7 ? -side : side;
      final at = p + normal * (side * (34 + rng.nextDouble() * 10));
      if (at.dx < 8 || at.dx > w - 8) continue;
      if (_distanceToRoad(at) < 30 || _distanceToNode(at) < 52) continue;
      if (_riverside && (at.dx - _riverX(at.dy, w)).abs() < w * .15) continue;
      final roll = rng.nextDouble();
      final level = (d.dx / len).abs() > .8;
      if (fences && level && roll < .3) {
        _fence(canvas, at, normal);
      } else if (roll < .62) {
        _bush(canvas, at, .8 + rng.nextDouble() * .4);
      } else {
        _flowerPatch(canvas, at, rng);
      }
    }
  }

  /// A thicket of trees and bushes just above the original illustration,
  /// so its dense forest carries on upward instead of stopping at a line.
  void _seamGrove(
    Canvas canvas,
    double w,
    double bottom, {
    List<double> rows = const [70.0, 40.0, 14.0],
  }) {
    final rng = math.Random(area.number * 31337 + rows.length);
    for (final row in rows) {
      for (var x = 6.0; x < w; x += 26 + rng.nextDouble() * 14) {
        final p = Offset(x, bottom - row + rng.nextDouble() * 10);
        if (_distanceToRoad(p) < 44 || _distanceToNode(p) < 58) continue;
        if (_distanceToRoad(p.translate(0, -34)) < 40) continue;
        if (row > 50 && rng.nextDouble() < .65) {
          _tree(canvas, p, 1.0 + rng.nextDouble() * .3, rng);
        } else {
          _bush(canvas, p, 1.1 + rng.nextDouble() * .4);
        }
      }
    }
  }

  void _bush(Canvas canvas, Offset p, double s) {
    final paint = Paint()..isAntiAlias = true;
    const blobs = [(-9.0, -6.0, 9.0), (9.0, -6.0, 9.0), (0.0, -11.0, 11.0)];
    paint.color = Colors.black.withValues(alpha: .10);
    canvas.drawOval(
      Rect.fromCenter(center: p.translate(0, 2), width: 36 * s, height: 8 * s),
      paint,
    );
    paint.color = _outline;
    for (final (dx, dy, r) in blobs) {
      canvas.drawCircle(p.translate(dx * s, dy * s), (r + 1.4) * s, paint);
    }
    paint.color = palette.foliageShade;
    for (final (dx, dy, r) in blobs) {
      canvas.drawCircle(p.translate(dx * s, dy * s), r * s, paint);
    }
    paint.color = palette.foliage;
    for (final (dx, dy, r) in blobs) {
      canvas.drawCircle(
        p.translate((dx - 1) * s, (dy - 2) * s),
        r * .78 * s,
        paint,
      );
    }
    paint.color = _highlight;
    canvas.drawCircle(p.translate(-3 * s, -15 * s), 3.6 * s, paint);
    canvas.drawCircle(p.translate(-11 * s, -9 * s), 2.6 * s, paint);
  }

  void _flower(Canvas canvas, Offset c, double r, Color petal) {
    final paint = Paint()..color = petal;
    for (var k = 0; k < 5; k++) {
      final a = k * math.pi * 2 / 5 - math.pi / 2;
      canvas.drawCircle(
        c + Offset(math.cos(a), math.sin(a)) * r,
        r * .8,
        paint,
      );
    }
    paint.color = const Color(0xFFFFC93C);
    canvas.drawCircle(c, r * .6, paint);
  }

  void _flowerPatch(Canvas canvas, Offset p, math.Random rng) {
    final leaf = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = palette.foliageShade;
    final colors = [
      palette.accent,
      Colors.white,
      palette.accent2,
      const Color(0xFFFF9EB8),
    ];
    for (var k = 0; k < 3; k++) {
      final c = p.translate(k * 9.0 - 9, -6.0 - (k == 1 ? 6 : 0));
      canvas.drawLine(c.translate(0, 8), c, leaf);
      _flower(canvas, c, 3.2, colors[rng.nextInt(colors.length)]);
    }
  }

  void _fence(Canvas canvas, Offset p, Offset normal) {
    // Run the fence along the road (perpendicular to the normal).
    var along = Offset(normal.dy, -normal.dx);
    if (along.dx < 0) along = -along;
    final rail = Paint()
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF9A6A3E);
    final post = Paint()..color = const Color(0xFF7E5230);
    final a = p - along * 16, b = p + along * 16;
    canvas.drawLine(a.translate(0, -12), b.translate(0, -12), rail);
    canvas.drawLine(a.translate(0, -5), b.translate(0, -5), rail);
    for (final q in [a, p, b]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: q.translate(0, -8), width: 5, height: 18),
          const Radius.circular(1.5),
        ),
        post,
      );
    }
    final cap = Paint()..color = const Color(0xFFC08A55);
    for (final q in [a, p, b]) {
      canvas.drawRect(Rect.fromLTWH(q.dx - 2.5, q.dy - 17, 5, 2), cap);
    }
  }

  void _tree(Canvas canvas, Offset p, double s, math.Random rng) {
    final paint = Paint()..isAntiAlias = true;
    // Shadow, trunk with a darker side, then a fluffy outlined canopy with
    // highlights, in the same storybook style as the first ten stages.
    paint.color = Colors.black.withValues(alpha: .12);
    canvas.drawOval(
      Rect.fromCenter(center: p.translate(0, 2), width: 36 * s, height: 9 * s),
      paint,
    );
    paint.color = const Color(0xFF8A5A34);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(p.dx - 4.5 * s, p.dy - 22 * s, 9 * s, 23 * s),
        Radius.circular(2 * s),
      ),
      paint,
    );
    paint.color = const Color(0xFF64401F);
    canvas.drawRect(
      Rect.fromLTWH(p.dx + 1 * s, p.dy - 22 * s, 3.5 * s, 23 * s),
      paint,
    );
    const blobs = [
      (-12.0, -26.0, 12.0),
      (12.0, -26.0, 12.0),
      (0.0, -31.0, 15.0),
      (-8.0, -42.0, 11.0),
      (8.0, -42.0, 11.0),
      (0.0, -50.0, 9.0),
    ];
    paint.color = _outline;
    for (final (dx, dy, r) in blobs) {
      canvas.drawCircle(p.translate(dx * s, dy * s), (r + 1.6) * s, paint);
    }
    paint.color = palette.foliageShade;
    for (final (dx, dy, r) in blobs) {
      canvas.drawCircle(p.translate(dx * s, dy * s), r * s, paint);
    }
    paint.color = palette.foliage;
    for (final (dx, dy, r) in blobs) {
      canvas.drawCircle(
        p.translate((dx - 1.5) * s, (dy - 2.5) * s),
        r * .8 * s,
        paint,
      );
    }
    paint.color = _highlight;
    for (final (dx, dy, r) in blobs.skip(2)) {
      canvas.drawCircle(
        p.translate((dx - r * .35) * s, (dy - r * .4) * s),
        r * .3 * s,
        paint,
      );
    }
    if (area.season == AreaSeason.spring && rng.nextBool()) {
      for (var i = 0; i < 5; i++) {
        _flower(
          canvas,
          p.translate((i * 7 - 14) * s, (-30 - (i % 2) * 10) * s),
          2.2 * s,
          i.isEven ? palette.accent : Colors.white,
        );
      }
    }
  }

  void _pine(Canvas canvas, Offset p, double s) {
    final paint = Paint()..color = const Color(0xFF7A5A3C);
    canvas.drawRect(
      Rect.fromCenter(
        center: p.translate(0, -4 * s),
        width: 6 * s,
        height: 12 * s,
      ),
      paint,
    );
    paint.color = area.season == AreaSeason.autumn
        ? const Color(0xFF3F7A4A)
        : palette.foliageShade;
    for (var i = 0; i < 3; i++) {
      final top = p.translate(0, (-46 + i * 12) * s);
      canvas.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..lineTo(top.dx - (12 + i * 5) * s, top.dy + 18 * s)
          ..lineTo(top.dx + (12 + i * 5) * s, top.dy + 18 * s)
          ..close(),
        paint,
      );
    }
    if (area.season == AreaSeason.winter) {
      paint.color = Colors.white.withValues(alpha: .85);
      canvas.drawCircle(p.translate(0, -44 * s), 4 * s, paint);
    }
  }

  void _bareTree(Canvas canvas, Offset p, double s) {
    final paint = Paint()
      ..color = const Color(0xFF7E6A5A)
      ..strokeWidth = 3 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p, p.translate(0, -36 * s), paint);
    paint.strokeWidth = 2 * s;
    canvas.drawLine(
      p.translate(0, -20 * s),
      p.translate(-12 * s, -32 * s),
      paint,
    );
    canvas.drawLine(
      p.translate(0, -26 * s),
      p.translate(11 * s, -38 * s),
      paint,
    );
  }

  void _trail(Canvas canvas) {
    final trail = layout.trail;
    if (trail.length < 2) return;
    final path = Path()..moveTo(trail.first.dx, trail.first.dy);
    for (final p in trail.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = 40
        ..color = palette.trailEdge,
    );
    canvas.drawPath(
      path,
      stroke
        ..strokeWidth = 33
        ..color = palette.trail,
    );
    if (!area.theme.isSpecial && area.road != RoadStyle.stairs) {
      // A lighter worn strip down the middle gives the road some depth.
      canvas.drawPath(
        path,
        stroke
          ..strokeWidth = 15
          ..color = Color.lerp(
            palette.trail,
            Colors.white,
            .4,
          )!.withValues(alpha: .55),
      );
    }
    switch (area.road) {
      case RoadStyle.stairs:
        _steps(canvas, trail);
      case RoadStyle.riverside:
        _bridges(canvas, trail);
      default:
        // A few pebbles along the center so the road reads as a path.
        final pebble = Paint()
          ..color = palette.trailEdge.withValues(alpha: .35);
        for (var i = 0; i < trail.length; i += 9) {
          final p = trail[i];
          canvas.drawCircle(p.translate(i.isEven ? 7 : -8, 0), 2, pebble);
        }
    }
  }

  /// Stone steps across the climbing parts of a stairs road.
  void _steps(Canvas canvas, List<Offset> trail) {
    final line = Paint()
      ..color = palette.trailEdge.withValues(alpha: .65)
      ..strokeWidth = 2;
    var since = 0.0;
    for (var i = 1; i < trail.length; i++) {
      final a = trail[i - 1], b = trail[i];
      final climbing = (b.dx - a.dx).abs() < .5;
      since += (b - a).distance;
      if (climbing && since >= 11) {
        since = 0;
        canvas.drawLine(b.translate(-15, 0), b.translate(15, 0), line);
      }
    }
  }

  /// Wooden bridges where a riverside road crosses the river.
  void _bridges(Canvas canvas, List<Offset> trail) {
    final w = layout.width;
    final plank = Paint()..color = const Color(0xFFB98552);
    final seam = Paint()
      ..color = const Color(0xFF7C5432)
      ..strokeWidth = 1.5;
    final rail = Paint()
      ..color = const Color(0xFF6E4A2C)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    var i = 1;
    while (i < trail.length) {
      if ((trail[i].dy - trail[i - 1].dy).abs() > .5) {
        i++;
        continue;
      }
      // A horizontal run: the bridge.
      final y = trail[i].dy;
      var j = i;
      while (j < trail.length && (trail[j].dy - y).abs() <= .5) {
        j++;
      }
      final xs = [trail[i - 1].dx, trail[j - 1].dx]..sort();
      final river = _riverX(y, w);
      final from = math.max(xs[0], river - w * (_riverHalfWidth + .03));
      final to = math.min(xs[1], river + w * (_riverHalfWidth + .03));
      if (to > from) {
        canvas.drawRect(Rect.fromLTRB(from, y - 17, to, y + 17), plank);
        for (var x = from + 6; x < to; x += 7) {
          canvas.drawLine(Offset(x, y - 17), Offset(x, y + 17), seam);
        }
        canvas.drawLine(Offset(from, y - 18), Offset(to, y - 18), rail);
        canvas.drawLine(Offset(from, y + 18), Offset(to, y + 18), rail);
      }
      i = j + 1;
    }
  }

  /// Sky band and horizon of the special worlds.
  void _specialSky(Canvas canvas, double w, double h) {
    final paint = Paint()..isAntiAlias = true;
    switch (area.theme) {
      case AreaTheme.onsen:
        paint.color = const Color(0xFFFFF1A8);
        canvas.drawCircle(Offset(w * .78, 60), 26, paint);
        _ridge(
          canvas,
          w,
          h,
          Color.lerp(palette.skyBottom, palette.foliageShade, .5)!,
        );
        _steam(canvas, Offset(w * .3, h - 30), 1.4);
        _steam(canvas, Offset(w * .62, h - 24), 1.1);
      case AreaTheme.desert:
        paint.color = const Color(0xFFFFE27A);
        canvas.drawCircle(Offset(w * .2, 58), 30, paint);
        paint.color = const Color(0xFFE2B86A);
        canvas.drawPath(
          Path()
            ..moveTo(w * .58, h - 30)
            ..lineTo(w * .7, h - 100)
            ..lineTo(w * .82, h - 30)
            ..close(),
          paint,
        );
        paint.color = palette.groundShade;
        canvas.drawPath(
          Path()
            ..moveTo(0, h - 26)
            ..quadraticBezierTo(w * .3, h - 70, w * .55, h - 30)
            ..quadraticBezierTo(w * .8, h - 4, w, h - 40)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          paint,
        );
      case AreaTheme.deepSea:
        // Light falling from the surface.
        paint.color = Colors.white.withValues(alpha: .12);
        for (var i = 0; i < 4; i++) {
          final x = w * (.15 + i * .24);
          canvas.drawPath(
            Path()
              ..moveTo(x, 0)
              ..lineTo(x + 30, 0)
              ..lineTo(x + 70, h)
              ..lineTo(x + 20, h)
              ..close(),
            paint,
          );
        }
      case AreaTheme.sweets:
        paint.color = const Color(0xFFFFF4B0);
        canvas.drawCircle(Offset(w * .8, 58), 24, paint);
        for (final c in [Offset(w * .25, 60), Offset(w * .55, 90)]) {
          paint.color = Colors.white.withValues(alpha: .9);
          canvas.drawCircle(c, 18, paint);
          canvas.drawCircle(c.translate(20, -6), 14, paint);
        }
        paint.color = const Color(0xFFFFB3CF);
        canvas.drawPath(
          Path()
            ..moveTo(0, h - 30)
            ..quadraticBezierTo(w * .25, h - 75, w * .5, h - 40)
            ..quadraticBezierTo(w * .75, h - 10, w, h - 55)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          paint,
        );
      case AreaTheme.heaven:
        paint.color = const Color(0xFFFFF6C8);
        canvas.drawCircle(Offset(w * .5, 56), 30, paint);
        paint.color = Colors.white;
        for (var i = 0; i < 6; i++) {
          canvas.drawCircle(
            Offset(w * (i / 5), h - 26 + (i % 2) * 8),
            34,
            paint,
          );
        }
      case AreaTheme.hell:
        // A cartoon volcano with a cheerful glow.
        paint.color = const Color(0xFF8E4FC4);
        canvas.drawPath(
          Path()
            ..moveTo(w * .25, h)
            ..lineTo(w * .45, h - 110)
            ..lineTo(w * .55, h - 110)
            ..lineTo(w * .75, h)
            ..close(),
          paint,
        );
        paint.color = palette.accent;
        canvas.drawOval(Rect.fromLTWH(w * .44, h - 118, w * .12, 14), paint);
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(
            Offset(w * (.47 + i * .03), h - 130 - i * 12.0),
            5,
            paint,
          );
        }
      case AreaTheme.cyber:
        paint.color = const Color(0xFFFFF3C4);
        canvas.drawCircle(Offset(w * .8, 46), 16, paint);
        // Neon skyline.
        final rng = math.Random(area.number);
        var x = 0.0;
        while (x < w) {
          final bw = 26 + rng.nextDouble() * 34,
              bh = 50 + rng.nextDouble() * 110;
          paint.color = const Color(0xFF2A2458);
          final r = Rect.fromLTWH(x, h - bh, bw, bh);
          canvas.drawRect(r, paint);
          paint.color = (rng.nextBool() ? palette.accent : palette.accent2)
              .withValues(alpha: .8);
          for (var wy = r.top + 8; wy < r.bottom - 6; wy += 12) {
            for (var wx = r.left + 5; wx < r.right - 6; wx += 9) {
              if (rng.nextDouble() < .45) {
                canvas.drawRect(Rect.fromLTWH(wx, wy, 4, 5), paint);
              }
            }
          }
          x += bw + 3;
        }
      case AreaTheme.space:
        _planet(canvas, Offset(w * .74, 74), 34, palette.foliage, ring: true);
        _planet(canvas, Offset(w * .2, 120), 14, palette.accent2);
      default:
        break;
    }
  }

  void _ridge(Canvas canvas, double w, double h, Color color) {
    canvas.drawPath(
      Path()
        ..moveTo(0, h - 40)
        ..lineTo(w * .2, h - 96)
        ..lineTo(w * .4, h - 52)
        ..lineTo(w * .62, h - 112)
        ..lineTo(w * .84, h - 56)
        ..lineTo(w, h - 80)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = color,
    );
  }

  void _steam(Canvas canvas, Offset p, double s) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * s
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: .8);
    for (var i = -1; i <= 1; i++) {
      final x = p.dx + i * 8 * s;
      canvas.drawPath(
        Path()
          ..moveTo(x, p.dy)
          ..quadraticBezierTo(x - 6 * s, p.dy - 10 * s, x, p.dy - 20 * s)
          ..quadraticBezierTo(x + 6 * s, p.dy - 30 * s, x, p.dy - 40 * s),
        paint,
      );
    }
  }

  void _planet(
    Canvas canvas,
    Offset c,
    double r,
    Color color, {
    bool ring = false,
  }) {
    canvas.drawCircle(c, r, Paint()..color = color);
    canvas.drawCircle(
      c.translate(-r * .3, -r * .3),
      r * .35,
      Paint()..color = Colors.white.withValues(alpha: .25),
    );
    if (ring) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: r * 3.2, height: r * .9),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = palette.accent.withValues(alpha: .85),
      );
    }
  }

  /// Ground decorations of the special worlds.
  void _specialMotif(
    Canvas canvas,
    Offset p,
    math.Random rng, {
    bool large = false,
  }) {
    final paint = Paint()..isAntiAlias = true;
    final s = (large ? 1.2 : .8) + rng.nextDouble() * .4;
    final pick = rng.nextInt(3);
    switch (area.theme) {
      case AreaTheme.onsen:
        if (pick == 0 || large) {
          // A steaming hot spring.
          paint.color = palette.groundShade;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 50 * s, height: 26 * s),
            paint,
          );
          paint.color = const Color(0xFF8ED0E6);
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 42 * s, height: 20 * s),
            paint,
          );
          _steam(canvas, p.translate(0, -6 * s), .6 * s);
        } else if (pick == 1) {
          // A stone lantern.
          paint.color = const Color(0xFFA8A190);
          canvas.drawRect(
            Rect.fromCenter(
              center: p.translate(0, -6 * s),
              width: 8 * s,
              height: 16 * s,
            ),
            paint,
          );
          canvas.drawRect(
            Rect.fromCenter(
              center: p.translate(0, -18 * s),
              width: 18 * s,
              height: 10 * s,
            ),
            paint,
          );
          paint.color = const Color(0xFFFFE08A);
          canvas.drawRect(
            Rect.fromCenter(
              center: p.translate(0, -18 * s),
              width: 8 * s,
              height: 6 * s,
            ),
            paint,
          );
          paint.color = const Color(0xFF8D8676);
          canvas.drawPath(
            Path()
              ..moveTo(p.dx - 13 * s, p.dy - 23 * s)
              ..lineTo(p.dx, p.dy - 32 * s)
              ..lineTo(p.dx + 13 * s, p.dy - 23 * s)
              ..close(),
            paint,
          );
        } else {
          _tree(canvas, p, s, rng);
        }
      case AreaTheme.desert:
        if (pick == 0 || large) {
          paint.color = palette.foliage;
          final r = Radius.circular(6 * s);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: p.translate(0, -16 * s),
                width: 12 * s,
                height: 34 * s,
              ),
              r,
            ),
            paint,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(p.dx - 16 * s, p.dy - 26 * s, 8 * s, 14 * s),
              r,
            ),
            paint,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(p.dx + 8 * s, p.dy - 30 * s, 8 * s, 16 * s),
              r,
            ),
            paint,
          );
        } else if (pick == 1) {
          paint.color = palette.groundShade;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 70 * s, height: 16 * s),
            paint,
          );
        } else {
          paint.color = const Color(0xFFC9A877);
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 22 * s, height: 13 * s),
            paint,
          );
        }
      case AreaTheme.deepSea:
        if (pick == 0 || large) {
          // Coral.
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * s
            ..strokeCap = StrokeCap.round
            ..color = palette.accent;
          canvas.drawLine(p, p.translate(0, -24 * s), paint);
          canvas.drawLine(
            p.translate(0, -10 * s),
            p.translate(-10 * s, -22 * s),
            paint,
          );
          canvas.drawLine(
            p.translate(0, -14 * s),
            p.translate(10 * s, -26 * s),
            paint,
          );
        } else if (pick == 1) {
          // Seaweed.
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * s
            ..strokeCap = StrokeCap.round
            ..color = palette.foliage;
          for (final dx in [-5.0, 4.0]) {
            canvas.drawPath(
              Path()
                ..moveTo(p.dx + dx * s, p.dy)
                ..quadraticBezierTo(
                  p.dx + (dx - 8) * s,
                  p.dy - 14 * s,
                  p.dx + dx * s,
                  p.dy - 26 * s,
                )
                ..quadraticBezierTo(
                  p.dx + (dx + 8) * s,
                  p.dy - 36 * s,
                  p.dx + dx * s,
                  p.dy - 44 * s,
                ),
              paint,
            );
          }
        } else {
          // A little fish.
          paint.color = palette.accent2;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 22 * s, height: 12 * s),
            paint,
          );
          canvas.drawPath(
            Path()
              ..moveTo(p.dx + 10 * s, p.dy)
              ..lineTo(p.dx + 18 * s, p.dy - 6 * s)
              ..lineTo(p.dx + 18 * s, p.dy + 6 * s)
              ..close(),
            paint,
          );
          paint.color = const Color(0xFF1B3354);
          canvas.drawCircle(p.translate(-6 * s, -1), 1.6 * s, paint);
        }
      case AreaTheme.sweets:
        if (pick == 0) {
          // Lollipop.
          paint
            ..color = const Color(0xFFFFFFFF)
            ..strokeWidth = 3 * s;
          canvas.drawLine(p, p.translate(0, -24 * s), paint);
          paint.color = rng.nextBool() ? palette.accent : palette.accent2;
          canvas.drawCircle(p.translate(0, -30 * s), 9 * s, paint);
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white;
          canvas.drawCircle(p.translate(0, -30 * s), 5 * s, paint);
        } else if (pick == 1 || large) {
          // Doughnut.
          paint.color = const Color(0xFFE8B77A);
          canvas.drawCircle(p, 14 * s, paint);
          paint.color = palette.accent;
          canvas.drawCircle(p, 11 * s, paint);
          paint.color = palette.ground;
          canvas.drawCircle(p, 4.5 * s, paint);
        } else {
          // Wrapped candy.
          paint.color = palette.accent2;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 18 * s, height: 11 * s),
            paint,
          );
          for (final d in [-1.0, 1.0]) {
            canvas.drawPath(
              Path()
                ..moveTo(p.dx + 8 * d * s, p.dy)
                ..lineTo(p.dx + 15 * d * s, p.dy - 6 * s)
                ..lineTo(p.dx + 15 * d * s, p.dy + 6 * s)
                ..close(),
              paint,
            );
          }
        }
      case AreaTheme.heaven:
        if (pick == 2 && !large) {
          _star(canvas, p, 6 * s, palette.accent);
        } else {
          paint.color = Colors.white;
          canvas.drawCircle(p, 13 * s, paint);
          canvas.drawCircle(p.translate(14 * s, 3 * s), 10 * s, paint);
          canvas.drawCircle(p.translate(-13 * s, 4 * s), 9 * s, paint);
          paint.color = palette.foliageShade;
          canvas.drawOval(
            Rect.fromCenter(
              center: p.translate(0, 10 * s),
              width: 40 * s,
              height: 6 * s,
            ),
            paint,
          );
        }
      case AreaTheme.hell:
        if (pick == 0 || large) {
          // A bubbling (friendly) lava pool.
          paint.color = const Color(0xFFE2683F);
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 46 * s, height: 22 * s),
            paint,
          );
          paint.color = palette.accent;
          canvas.drawOval(
            Rect.fromCenter(center: p, width: 38 * s, height: 16 * s),
            paint,
          );
          paint.color = Colors.white.withValues(alpha: .7);
          canvas.drawCircle(p.translate(-8 * s, -2 * s), 2.5 * s, paint);
          canvas.drawCircle(p.translate(7 * s, 1 * s), 2 * s, paint);
        } else if (pick == 1) {
          // Purple crystals.
          paint.color = palette.foliage;
          for (final dx in [-7.0, 0.0, 7.0]) {
            canvas.drawPath(
              Path()
                ..moveTo(p.dx + dx * s - 5 * s, p.dy)
                ..lineTo(p.dx + dx * s, p.dy - (dx == 0 ? 26 : 16) * s)
                ..lineTo(p.dx + dx * s + 5 * s, p.dy)
                ..close(),
              paint,
            );
          }
        } else {
          // A small cartoon flame.
          paint.color = palette.accent2;
          canvas.drawPath(
            Path()
              ..moveTo(p.dx, p.dy - 22 * s)
              ..quadraticBezierTo(p.dx + 12 * s, p.dy - 6 * s, p.dx, p.dy)
              ..quadraticBezierTo(
                p.dx - 12 * s,
                p.dy - 6 * s,
                p.dx,
                p.dy - 22 * s,
              ),
            paint,
          );
          paint.color = palette.accent;
          canvas.drawCircle(p.translate(0, -6 * s), 4 * s, paint);
        }
      case AreaTheme.cyber:
        if (pick == 0 || large) {
          // A neon-lit building.
          final r = Rect.fromCenter(
            center: p.translate(0, -20 * s),
            width: 30 * s,
            height: 44 * s,
          );
          paint.color = palette.foliage;
          canvas.drawRect(r, paint);
          paint.color = (rng.nextBool() ? palette.accent : palette.accent2)
              .withValues(alpha: .85);
          for (var y = r.top + 5; y < r.bottom - 5; y += 8) {
            canvas.drawRect(
              Rect.fromLTWH(r.left + 5, y, r.width - 10, 2.5),
              paint,
            );
          }
        } else if (pick == 1) {
          // A neon sign.
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = palette.accent;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: p.translate(0, -12 * s),
                width: 34 * s,
                height: 16 * s,
              ),
              const Radius.circular(4),
            ),
            paint,
          );
        } else {
          paint.color = palette.accent2.withValues(alpha: .7);
          canvas.drawCircle(p, 3 * s, paint);
        }
      case AreaTheme.space:
        if (pick == 0 || large) {
          _planet(
            canvas,
            p,
            10 * s,
            rng.nextBool() ? palette.foliage : palette.accent2,
            ring: rng.nextBool(),
          );
        } else {
          _star(canvas, p, 5 * s, palette.accent);
        }
      default:
        break;
    }
  }

  void _star(Canvas canvas, Offset c, double r, Color color) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * .45;
      final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  /// Twinkles for the night, sea and sky worlds.
  void _sparkles(Canvas canvas, double w, double bottom, math.Random rng) {
    final color = switch (area.theme) {
      AreaTheme.space || AreaTheme.cyber => Colors.white.withValues(alpha: .8),
      AreaTheme.deepSea => Colors.white.withValues(alpha: .35),
      AreaTheme.heaven => palette.accent.withValues(alpha: .8),
      _ => null,
    };
    if (color == null) return;
    final paint = Paint()..color = color;
    for (var i = 0; i < bottom / 18; i++) {
      final p = Offset(
        rng.nextDouble() * w,
        200 + rng.nextDouble() * (bottom - 200),
      );
      if (area.theme == AreaTheme.deepSea) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2;
        canvas.drawCircle(p, 2 + rng.nextDouble() * 3, paint);
      } else {
        canvas.drawCircle(p, .8 + rng.nextDouble() * 1.4, paint);
      }
    }
  }

  void _snowfall(Canvas canvas, double w, double bottom, math.Random rng) {
    final paint = Paint()..color = Colors.white.withValues(alpha: .8);
    for (var i = 0; i < bottom / 14; i++) {
      canvas.drawCircle(
        Offset(rng.nextDouble() * w, rng.nextDouble() * bottom),
        1.4 + rng.nextDouble() * 1.6,
        paint,
      );
    }
  }

  void _leaves(Canvas canvas, double w, double bottom, math.Random rng) {
    final paint = Paint();
    for (var i = 0; i < bottom / 40; i++) {
      paint.color = (rng.nextBool() ? palette.accent : palette.accent2)
          .withValues(alpha: .8);
      canvas.save();
      canvas.translate(rng.nextDouble() * w, rng.nextDouble() * bottom);
      canvas.rotate(rng.nextDouble() * math.pi);
      canvas.drawOval(const Rect.fromLTWH(-4, -2.5, 8, 5), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(AreaScenePainter old) =>
      old.area != area ||
      old.layout.width != layout.width ||
      old.roadOnly != roadOnly ||
      old.seamOnly != seamOnly;
}
