import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'stage_areas.dart';
import 'stage_layout.dart';

// ---------------------------------------------------------------------------
// What moves on a map. All positions are fractions (0–1) of the map's width
// and height, so a spec can be written for any background image, including
// the wider horizontally scrolling maps being prepared.
// ---------------------------------------------------------------------------

enum WaterKind { river, pond, waterfall, sea }

class WaterFeature {
  final WaterKind kind;

  /// River centerline (bottom to top) for [WaterKind.river].
  final List<Offset> path;

  /// River width as a fraction of the map width.
  final double width;

  /// Extent of a pond, waterfall or sea.
  final Rect area;
  const WaterFeature.river(this.path, {required this.width})
    : kind = WaterKind.river,
      area = Rect.zero;
  const WaterFeature.pond(this.area)
    : kind = WaterKind.pond,
      path = const [],
      width = 0;
  const WaterFeature.waterfall(this.area)
    : kind = WaterKind.waterfall,
      path = const [],
      width = 0;
  const WaterFeature.sea(this.area)
    : kind = WaterKind.sea,
      path = const [],
      width = 0;
}

/// Particles drifting over the whole map, chosen per area theme.
enum DriftKind {
  petals, // 春
  fireflies, // 夏（光の粒・ほたる）
  leaves, // 秋
  snow, // 冬
  bubbles, // 深海
  twinkle, // 宇宙・ネオンの街の星
  steam, // 温泉
  sand, // 砂漠
  sparkles, // 天国
  embers, // 地獄（ゆっくり、やさしく）
  none,
}

class MapAnimationSpec {
  final List<WaterFeature> water;
  final DriftKind drift;

  /// Road centerline, for butterflies to follow.
  final List<Offset> road;
  final bool butterflies, fishJumps, birds;
  const MapAnimationSpec({
    this.water = const [],
    this.drift = DriftKind.none,
    this.road = const [],
    this.butterflies = false,
    this.fishJumps = false,
    this.birds = false,
  });
}

DriftKind driftFor(ForestArea area) => switch (area.theme) {
  AreaTheme.deepSea => DriftKind.bubbles,
  AreaTheme.space || AreaTheme.cyber => DriftKind.twinkle,
  AreaTheme.onsen => DriftKind.steam,
  AreaTheme.desert => DriftKind.sand,
  AreaTheme.heaven => DriftKind.sparkles,
  AreaTheme.hell => DriftKind.embers,
  AreaTheme.sweets => DriftKind.petals,
  _ => switch (area.season) {
    AreaSeason.spring => DriftKind.petals,
    AreaSeason.summer || AreaSeason.dusk => DriftKind.fireflies,
    AreaSeason.autumn => DriftKind.leaves,
    AreaSeason.winter => DriftKind.snow,
    AreaSeason.special => DriftKind.none,
  },
};

/// The spec for the current painted placeholder maps, derived from the same
/// layout the scenery uses. When an area's illustration is connected, its
/// own spec (measured on the image) replaces this.
MapAnimationSpec placeholderAnimationSpec(ForestArea area, AreaLayout layout) {
  final w = layout.width, h = layout.height;
  Offset n(Offset p) => Offset(p.dx / w, p.dy / h);
  final painted = h - layout.legacyHeight;
  final water = <WaterFeature>[];
  if (area.road == RoadStyle.riverside) {
    water.add(
      WaterFeature.river([
        for (var y = painted; y >= 200; y -= 24)
          n(Offset(riverCenterX(area, y, w), y)),
      ], width: riverHalfWidthFraction * 2),
    );
  }
  if (area.theme == AreaTheme.seaside) {
    water.add(WaterFeature.sea(Rect.fromLTRB(0, 210 / h, .26, painted / h)));
  }
  if (layout.legacyHeight > 0) {
    // The original 花咲く小道 illustration: its waterfall and two pools.
    Rect legacy(double l, double t, double r, double b) => Rect.fromLTRB(
      l,
      (painted + t * layout.legacyHeight) / h,
      r,
      (painted + b * layout.legacyHeight) / h,
    );
    water
      ..add(WaterFeature.waterfall(legacy(.30, .105, .39, .37)))
      ..add(WaterFeature.pond(legacy(.34, .375, .52, .41)))
      ..add(WaterFeature.pond(legacy(.69, .515, .88, .545)));
  }
  final nature = !area.theme.isSpecial;
  final warm =
      area.season == AreaSeason.spring || area.season == AreaSeason.summer;
  return MapAnimationSpec(
    water: water,
    drift: driftFor(area),
    road: [for (final p in layout.trail) n(p)],
    butterflies: (nature && warm) || area.theme == AreaTheme.sweets,
    fishJumps:
        water.any((f) => f.kind != WaterKind.waterfall) &&
        area.season != AreaSeason.winter &&
        area.theme != AreaTheme.heaven,
    birds:
        (nature && area.theme != AreaTheme.snowfield) ||
        area.theme == AreaTheme.onsen,
  );
}

// ---------------------------------------------------------------------------
// Gentle motion rules (older players): slow, small, no strong flashing.
// ---------------------------------------------------------------------------

/// Frames per second the layer redraws at (instead of 60) to save battery.
const animationFps = 24.0;

/// Breathing brightness for anything that glows: a narrow range and a slow
/// period (never a flash).
double glowAlpha(
  double t,
  double phase, {
  double min = .18,
  double max = .55,
}) => min + (max - min) * (.5 + .5 * math.sin(t * 2 * math.pi / 4.5 + phase));

/// The map is split into square cells; only cells on screen are computed
/// and drawn, so off-screen parts of a long map cost nothing.
const animationCell = 480.0;

Iterable<(int, int)> visibleCells(Rect visible, Size map) sync* {
  final r = visible.intersect(Offset.zero & map);
  if (r.isEmpty || r.width <= 0 || r.height <= 0) return;
  final c0 = (r.left / animationCell).floor(),
      c1 = ((r.right - .01) / animationCell).floor();
  final r0 = (r.top / animationCell).floor(),
      r1 = ((r.bottom - .01) / animationCell).floor();
  for (var row = r0; row <= r1; row++) {
    for (var col = c0; col <= c1; col++) {
      yield (col, row);
    }
  }
}

// ---------------------------------------------------------------------------
// The layer widget.
// ---------------------------------------------------------------------------

/// Draws the moving elements over a static map. It runs only while enabled,
/// the route is visible (TickerMode) and part of the map is on screen.
class MapAnimationLayer extends StatefulWidget {
  final MapAnimationSpec spec;
  final Size mapSize;

  /// The part of the map currently on screen, in map coordinates.
  final ValueListenable<Rect> viewport;
  final bool enabled;
  const MapAnimationLayer({
    super.key,
    required this.spec,
    required this.mapSize,
    required this.viewport,
    this.enabled = true,
  });

  @override
  State<MapAnimationLayer> createState() => _MapAnimationLayerState();
}

class _MapAnimationLayerState extends State<MapAnimationLayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  bool get _onScreen {
    final v = widget.viewport.value;
    return v.overlaps(Offset.zero & widget.mapSize);
  }

  void _tick(Duration elapsed) {
    if ((elapsed - _last).inMicroseconds >= 1e6 / animationFps) {
      _last = elapsed;
      _time.value = elapsed.inMicroseconds / 1e6;
    }
  }

  void _sync() {
    final run =
        widget.enabled && TickerMode.valuesOf(context).enabled && _onScreen;
    if (run && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.viewport.addListener(_onViewport);
  }

  void _onViewport() {
    if (mounted) _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(MapAnimationLayer old) {
    super.didUpdateWidget(old);
    if (old.viewport != widget.viewport) {
      old.viewport.removeListener(_onViewport);
      widget.viewport.addListener(_onViewport);
    }
    _sync();
  }

  @override
  void dispose() {
    widget.viewport.removeListener(_onViewport);
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: widget.mapSize,
            painter: MapAnimationPainter(
              widget.spec,
              time: _time,
              viewport: widget.viewport,
            ),
          ),
        ),
      ),
    );
  }
}

/// Stateless drawing: every particle's position is a function of the time
/// and a per-cell seed, so nothing accumulates and nothing off screen is
/// computed.
class MapAnimationPainter extends CustomPainter {
  final MapAnimationSpec spec;
  final ValueListenable<double> time;
  final ValueListenable<Rect> viewport;
  MapAnimationPainter(this.spec, {required this.time, required this.viewport})
    : super(repaint: Listenable.merge([time, viewport]));

  static double _hash(int a, int b, int c) {
    final x = math.sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453;
    return x - x.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final visible = viewport.value.inflate(24).intersect(Offset.zero & size);
    if (visible.isEmpty) return;
    canvas.save();
    canvas.clipRect(visible);
    for (final water in spec.water) {
      _water(canvas, size, water, visible, t);
    }
    final cells = visibleCells(visible, size).toList();
    for (final (col, row) in cells) {
      final cell = Rect.fromLTWH(
        col * animationCell,
        row * animationCell,
        animationCell,
        animationCell,
      ).intersect(Offset.zero & size);
      _drift(canvas, cell, col, row, t);
      if (spec.birds) _bird(canvas, cell, col, row, t);
    }
    if (spec.butterflies) _butterflies(canvas, size, visible, t);
    canvas.restore();
  }

  // --- water -------------------------------------------------------------

  void _water(
    Canvas canvas,
    Size size,
    WaterFeature f,
    Rect visible,
    double t,
  ) {
    final paint = Paint()..isAntiAlias = true;
    switch (f.kind) {
      case WaterKind.river:
        final pts = [
          for (final p in f.path) Offset(p.dx * size.width, p.dy * size.height),
        ];
        final half = f.width * size.width / 2;
        for (var i = 0; i < pts.length; i += 2) {
          final p = pts[i];
          if (!visible.inflate(20).contains(p)) continue;
          for (var k = 0; k < 2; k++) {
            final drift = (t * 6 + _hash(i, k, 1) * 40) % 40 - 20;
            final x = p.dx + (_hash(i, k, 2) - .5) * half * 1.4;
            final y = p.dy + drift;
            paint.color = const Color(0xFFFFFFFF).withValues(
              alpha: glowAlpha(t, _hash(i, k, 3) * 6, min: .12, max: .45),
            );
            canvas.drawOval(
              Rect.fromCenter(center: Offset(x, y), width: 8, height: 3),
              paint,
            );
          }
          if (spec.fishJumps && i % 18 == 0) _fish(canvas, p, i, t);
        }
      case WaterKind.pond || WaterKind.sea:
        final r = Rect.fromLTRB(
          f.area.left * size.width,
          f.area.top * size.height,
          f.area.right * size.width,
          f.area.bottom * size.height,
        );
        final on = r.intersect(visible);
        if (on.isEmpty || on.width <= 0 || on.height <= 0) return;
        final count = math.min(14, (on.width * on.height / 2600).ceil() + 2);
        final seed = (r.left + r.top).round();
        for (var k = 0; k < count; k++) {
          final x = on.left + _hash(seed, k, 1) * on.width;
          final y =
              on.top + _hash(seed, k, 2) * on.height + math.sin(t * .8 + k) * 2;
          paint.color = const Color(0xFFFFFFFF).withValues(
            alpha: glowAlpha(t, _hash(seed, k, 3) * 6, min: .1, max: .42),
          );
          canvas.drawOval(
            Rect.fromCenter(center: Offset(x, y), width: 7, height: 2.6),
            paint,
          );
        }
        if (spec.fishJumps) _fish(canvas, on.center, seed, t);
      case WaterKind.waterfall:
        final r = Rect.fromLTRB(
          f.area.left * size.width,
          f.area.top * size.height,
          f.area.right * size.width,
          f.area.bottom * size.height,
        );
        if (!r.overlaps(visible)) return;
        paint.color = const Color(0xFFFFFFFF).withValues(alpha: .4);
        for (var k = 0; k < 10; k++) {
          final x = r.left + _hash(k, 7, 1) * r.width;
          final y = r.top + ((t * 38 + _hash(k, 7, 2) * r.height) % r.height);
          canvas.drawCircle(Offset(x, y), 1.4 + _hash(k, 7, 3), paint);
        }
    }
  }

  /// Now and then a fish jumps in an arc and leaves a ring on the water.
  void _fish(Canvas canvas, Offset at, int seed, double t) {
    const period = 9.0, jump = 1.4, ring = 1.2;
    final local = (t + _hash(seed, 3, 9) * period) % period;
    final paint = Paint()..isAntiAlias = true;
    if (local < jump) {
      final u = local / jump;
      final p = at + Offset(-14 + 28 * u, -26 * math.sin(u * math.pi));
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate((u - .5) * 1.6);
      paint.color = const Color(0xFFF2A65A);
      canvas.drawOval(const Rect.fromLTWH(-6, -2.5, 12, 5), paint);
      canvas.drawPath(
        Path()
          ..moveTo(-6, 0)
          ..lineTo(-10, -3)
          ..lineTo(-10, 3)
          ..close(),
        paint,
      );
      canvas.restore();
    } else if (local < jump + ring) {
      final u = (local - jump) / ring;
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0xFFFFFFFF).withValues(alpha: .45 * (1 - u));
      canvas.drawOval(
        Rect.fromCenter(
          center: at + const Offset(14, 0),
          width: 10 + 16 * u,
          height: 4 + 6 * u,
        ),
        paint,
      );
    }
  }

  // --- drifting particles --------------------------------------------------

  void _drift(Canvas canvas, Rect cell, int col, int row, double t) {
    if (spec.drift == DriftKind.none) return;
    final paint = Paint()..isAntiAlias = true;
    const count = 5;
    for (var k = 0; k < count; k++) {
      final hx = _hash(col, row, k * 3), hy = _hash(col, row, k * 3 + 1);
      final phase = _hash(col, row, k * 3 + 2) * 6.28;
      double fall(double speed) =>
          cell.top + ((hy * cell.height + t * speed) % cell.height);
      double rise(double speed) =>
          cell.bottom - ((hy * cell.height + t * speed) % cell.height);
      final sway = math.sin(t * .7 + phase) * 10;
      switch (spec.drift) {
        case DriftKind.petals || DriftKind.leaves:
          final p = Offset(cell.left + hx * cell.width + sway, fall(12));
          paint.color = spec.drift == DriftKind.petals
              ? const Color(0xFFF7B3C4).withValues(alpha: .8)
              : (k.isEven ? const Color(0xFFE08A3C) : const Color(0xFFD9583B))
                    .withValues(alpha: .8);
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(t * .5 + phase);
          canvas.drawOval(
            spec.drift == DriftKind.petals
                ? const Rect.fromLTWH(-3.5, -2, 7, 4)
                : const Rect.fromLTWH(-5, -2.5, 10, 5),
            paint,
          );
          canvas.restore();
        case DriftKind.snow:
          paint.color = const Color(0xFFFFFFFF).withValues(alpha: .85);
          canvas.drawCircle(
            Offset(cell.left + hx * cell.width + sway * .6, fall(10)),
            2.2,
            paint,
          );
        case DriftKind.fireflies || DriftKind.sparkles:
          final p = Offset(
            cell.left + hx * cell.width + math.sin(t * .3 + phase) * 16,
            cell.top + hy * cell.height + math.cos(t * .25 + phase) * 12,
          );
          final base = spec.drift == DriftKind.fireflies
              ? const Color(0xFFE8F27A)
              : const Color(0xFFFFE9A0);
          final a = glowAlpha(t, phase, min: .15, max: .55);
          paint.color = base.withValues(alpha: a * .35);
          canvas.drawCircle(p, 6, paint);
          paint.color = base.withValues(alpha: a);
          canvas.drawCircle(p, 2, paint);
        case DriftKind.bubbles:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFFFFFFFF).withValues(alpha: .45);
          canvas.drawCircle(
            Offset(cell.left + hx * cell.width + sway * .5, rise(14)),
            2.5 + hx * 3,
            paint,
          );
          paint.style = PaintingStyle.fill;
        case DriftKind.twinkle:
          final a = glowAlpha(t, phase, min: .25, max: .7);
          paint.color = const Color(0xFFFFFFFF).withValues(alpha: a);
          canvas.drawCircle(
            Offset(cell.left + hx * cell.width, cell.top + hy * cell.height),
            1.6,
            paint,
          );
        case DriftKind.steam:
          final u = ((hy + t / 9) % 1);
          final p = Offset(
            cell.left + hx * cell.width + math.sin(u * 6 + phase) * 6,
            cell.bottom - u * cell.height * .6 - 20,
          );
          paint.color = const Color(
            0xFFFFFFFF,
          ).withValues(alpha: .28 * math.sin(u * math.pi));
          canvas.drawCircle(p, 10 + u * 10, paint);
        case DriftKind.sand:
          paint.color = const Color(0xFFD9B26E).withValues(alpha: .6);
          final x = cell.left + ((hx * cell.width + t * 15) % cell.width);
          canvas.drawCircle(
            Offset(x, cell.top + hy * cell.height + sway * .3),
            1.5,
            paint,
          );
        case DriftKind.embers:
          final a = glowAlpha(t, phase, min: .3, max: .6);
          paint.color = const Color(0xFFFFB347).withValues(alpha: a);
          canvas.drawCircle(
            Offset(cell.left + hx * cell.width + sway * .4, rise(8)),
            2.2,
            paint,
          );
        case DriftKind.none:
          break;
      }
    }
  }

  // --- creatures -----------------------------------------------------------

  /// One or two butterflies drift gently along the road on screen.
  void _butterflies(Canvas canvas, Size size, Rect visible, double t) {
    final road = [
      for (final p in spec.road) Offset(p.dx * size.width, p.dy * size.height),
    ].where(visible.contains).toList();
    if (road.length < 12) return;
    for (var b = 0; b < 2; b++) {
      final u = (t / 26 + b * .5) % 1;
      final back = u < .5 ? u * 2 : 2 - u * 2; // there and back
      final p =
          road[(back * (road.length - 1)).round()] +
          Offset(math.sin(t * .9 + b) * 14, -18 + math.cos(t * 1.1 + b) * 8);
      final flap = .45 + .55 * math.sin(t * 2 * math.pi * .8 + b).abs();
      final paint = Paint()
        ..color = (b.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFFFE07A))
            .withValues(alpha: .9);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.scale(flap, 1);
      canvas.drawOval(const Rect.fromLTWH(-7, -5, 7, 7), paint);
      canvas.drawOval(const Rect.fromLTWH(0, -5, 7, 7), paint);
      canvas.restore();
    }
  }

  /// Now and then a bird crosses the upper part of a cell, slowly.
  void _bird(Canvas canvas, Rect cell, int col, int row, double t) {
    const period = 18.0, flight = 9.0;
    final local = (t + _hash(col, row, 40) * period) % period;
    if (local > flight) return;
    final u = local / flight;
    final ltr = _hash(col, row, 41) > .5;
    final x = ltr
        ? cell.left - 20 + u * (cell.width + 40)
        : cell.right + 20 - u * (cell.width + 40);
    final y = cell.top + 60 + _hash(col, row, 42) * 80 + math.sin(u * 6) * 4;
    final wing = 5 + 3 * math.sin(t * 2 * math.pi * .7);
    canvas.drawPath(
      Path()
        ..moveTo(x - 8, y - wing)
        ..quadraticBezierTo(x - 3, y - 1, x, y)
        ..quadraticBezierTo(x + 3, y - 1, x + 8, y - wing),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF4A4A4A).withValues(alpha: .7),
    );
  }

  @override
  bool shouldRepaint(MapAnimationPainter old) => old.spec != spec;
}
