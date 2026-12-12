import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'press_feedback.dart';
import 'rabbit_mascot.dart';
import 'area_scene_painter.dart';
import 'map_animation.dart';
import 'stage_areas.dart';
import 'stage_journey.dart';
import 'stage_layout.dart';

class StageStars extends StatelessWidget {
  final int count;
  final bool animate;
  final double size;
  const StageStars({
    super.key,
    required this.count,
    this.animate = false,
    this.size = 24,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    label: '星$count / 3',
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: animate ? 0 : 1, end: 1),
        duration: Duration(
          milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 800,
        ),
        builder: (context, t, child) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Transform.translate(
                offset: Offset(0, i == 1 ? -5 : 0),
                child: Transform.scale(
                  scale: i < count
                      ? .8 +
                            .2 *
                                Curves.easeOutBack.transform(
                                  ((t - i * .14) / .72).clamp(0, 1),
                                )
                      : 1,
                  child: Icon(
                    i < count ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: size,
                    color: i < count
                        ? const Color(0xFFFFC62D)
                        : const Color(0xFF797C77),
                    shadows: [
                      Shadow(
                        color: i < count
                            ? const Color(0xFF9A682B)
                            : Colors.white,
                        offset: const Offset(0, 1),
                        blurRadius: animate ? math.sin(t * math.pi) * 9 : 0,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class ForestStageMap extends StatefulWidget {
  final StageJourney journey;
  final ValueChanged<int> onSelect;
  final VoidCallback onNormalModes;
  final bool reduceMotion;
  const ForestStageMap({
    super.key,
    required this.journey,
    required this.onSelect,
    required this.onNormalModes,
    this.reduceMotion = false,
  });
  @override
  State<ForestStageMap> createState() => _ForestStageMapState();
}

class _ForestStageMapState extends State<ForestStageMap>
    with WidgetsBindingObserver {
  final scroll = ScrollController();
  static const markerWidth = 68.0;
  static const markerHeight = 64.0;
  bool appActive = true;

  /// The part of the map on screen, for the animation layer to draw (and
  /// run) only where the player can see.
  final viewport = ValueNotifier<Rect>(Rect.zero);
  Size _viewportSize = Size.zero;
  MapAnimationSpec? _spec;

  void _updateViewport() {
    final offset = scroll.hasClients ? scroll.offset : 0.0;
    viewport.value = Offset(0, offset) & _viewportSize;
  }

  late int lastFrontier;

  /// The area shown; it follows the current stage unless the player browses.
  late ForestArea area;
  AreaLayout? _layout;

  AreaLayout layoutFor(double width) {
    final cached = _layout;
    if (cached != null &&
        cached.width == width &&
        cached.nodes.containsKey(area.firstStage)) {
      return cached;
    }
    _spec = null;
    return _layout = layoutArea(area, width);
  }

  int get areaCleared => [
    for (var id = area.firstStage; id <= area.lastStage; id++) id,
  ].where((id) => (widget.journey.stars[id] ?? 0) > 0).length;

  bool canOpen(ForestArea target) => widget.journey.unlocked(target.firstStage);

  void showArea(ForestArea target) {
    if (target == area || !canOpen(target)) return;
    setState(() {
      area = target;
      _layout = null;
    });
    revealFrontier();
  }

  /// Scrolls so the current stage is comfortably in view (or, in an area
  /// without it, to the area's start at the bottom).
  void revealFrontier() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      final width = context.size?.width ?? 0;
      if (width <= 0) return;
      final layout = layoutFor(width);
      final viewport = scroll.position.viewportDimension;
      final frontier = layout.nodes[widget.journey.frontier];
      final target = frontier == null
          ? scroll.position.maxScrollExtent
          : frontier.dy - viewport * .62;
      final safeTarget = target.clamp(0.0, scroll.position.maxScrollExtent);
      if ((scroll.position.pixels - safeTarget).abs() < 1) return;
      scroll.jumpTo(safeTarget);
    });
  }

  @override
  void initState() {
    super.initState();
    lastFrontier = widget.journey.frontier;
    area = areaOfStage(lastFrontier);
    WidgetsBinding.instance.addObserver(this);
    scroll.addListener(_updateViewport);
    revealFrontier();
  }

  @override
  void didUpdateWidget(ForestStageMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (lastFrontier != widget.journey.frontier) {
      lastFrontier = widget.journey.frontier;
      final next = areaOfStage(lastFrontier);
      if (next != area) {
        area = next;
        _layout = null;
      }
      revealFrontier();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active != appActive && mounted) setState(() => appActive = active);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    scroll.removeListener(_updateViewport);
    scroll.dispose();
    viewport.dispose();
    super.dispose();
  }

  void explain() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('小道の星を集めよう'),
      content: const Text(
        '3回以内で正解：星3つ\n6回以内で正解：星2つ\n7回以上でも正解：星1つ\n\n何度でも挑戦できます。いちばん良い星が残ります。\nステージでは星を集めます。コインや今日の目標は通常モードで楽しめます。',
        style: TextStyle(fontSize: 19, height: 1.5),
      ),
      scrollable: true,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('とじる'),
        ),
      ],
    ),
  );

  Widget areaArrow({required bool next}) {
    final index = area.number - 1 + (next ? 1 : -1);
    final target = index >= 0 && index < forestAreas.length
        ? forestAreas[index]
        : null;
    final enabled = target != null && canOpen(target);
    return IconButton(
      key: ValueKey(next ? 'area-next' : 'area-previous'),
      tooltip: target == null
          ? null
          : enabled
          ? '${next ? '次' : '前'}のエリア「${target.name}」へ'
          : '前のエリアをすべてクリアすると進めます',
      onPressed: enabled ? () => showArea(target) : null,
      icon: Icon(next ? Icons.chevron_right : Icons.chevron_left, size: 30),
      color: const Color(0xFF28543C),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
    );
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final cleared = areaCleared;
    final allCleared = cleared == stagesPerArea;
    final nextArea = area.number < forestAreas.length
        ? forestAreas[area.number]
        : null;
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          padding: const EdgeInsets.fromLTRB(8, 2, 6, 2),
          decoration: BoxDecoration(
            color: const Color(0xF5FFF9E7),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFFD6BD86)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  RabbitMascot(
                    width: 34,
                    height: 44,
                    animateIdle: false,
                    mood: widget.journey.cleared > 0
                        ? RabbitMood.happy
                        : RabbitMood.greeting,
                    event: widget.journey.frontier,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        area.name,
                        key: const ValueKey('stage-area-name'),
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: 'ZenMaru',
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF28543C),
                        ),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: TextButton(
                      key: const ValueKey('stage-star-help'),
                      onPressed: explain,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(48, 44),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.star_rounded,
                              size: 20,
                              color: Color(0xFFE0A526),
                            ),
                            SizedBox(width: 2),
                            Text(
                              '星の見かた',
                              maxLines: 1,
                              style: TextStyle(fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  areaArrow(next: false),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        narrow
                            ? 'エリア${area.number}／${forestAreas.length}・$cleared/$stagesPerArea クリア'
                            : 'エリア${area.number}／${forestAreas.length}・$cleared / $stagesPerArea ステージをクリア',
                        key: const ValueKey('stage-progress'),
                        maxLines: 1,
                        style: const TextStyle(fontSize: 16, height: 1.2),
                      ),
                    ),
                  ),
                  areaArrow(next: true),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final layout = layoutFor(bounds.maxWidth);
              // The map shrinks with the screen, so the markers shrink with
              // it: otherwise close stages overlap on narrow phones.
              final markerScale = (bounds.maxWidth / 400).clamp(.82, 1.0);
              final painted = layout.height - layout.legacyHeight;
              final spec = _spec ??= placeholderAnimationSpec(area, layout);
              final size = Size(bounds.maxWidth, bounds.maxHeight);
              if (size != _viewportSize) {
                _viewportSize = size;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _updateViewport();
                });
              }
              double markerLeft(Offset node) => (node.dx - markerWidth / 2)
                  .clamp(0.0, bounds.maxWidth - markerWidth);
              return SingleChildScrollView(
                key: const ValueKey('stage-map-scroll'),
                controller: scroll,
                child: SizedBox(
                  key: ValueKey('stage-area-map-${area.number}'),
                  height: layout.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (area.image != null)
                        // Road-free scenery repeated down the map.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: layout.height - layout.legacyHeight,
                          child: ExcludeSemantics(
                            child: IgnorePointer(
                              child: Image.asset(
                                area.image!,
                                fit: BoxFit.fitWidth,
                                repeat: ImageRepeat.repeatY,
                                alignment: Alignment.topCenter,
                                cacheWidth: 1080,
                              ),
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: ExcludeSemantics(
                          child: IgnorePointer(
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: AreaScenePainter(
                                  area,
                                  layout,
                                  roadOnly: area.image != null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (layout.legacyHeight > 0) ...[
                        // The original 花咲く小道 illustration under stages
                        // 1-10; its anchors keep their measured positions.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: painted,
                          height: layout.legacyHeight,
                          child: ExcludeSemantics(
                            child: IgnorePointer(
                              child: Image.asset(
                                legacyMapAsset,
                                fit: BoxFit.fill,
                                cacheWidth: 1000,
                              ),
                            ),
                          ),
                        ),
                        // Soft seam where the painted road continues upward.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: painted - 1,
                          // Taller and eased, so the flat painted ground
                          // melts into the illustration instead of ending
                          // on a hard line.
                          height: 60,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    paletteFor(
                                      area,
                                    ).ground.withValues(alpha: .6),
                                    paletteFor(
                                      area,
                                    ).ground.withValues(alpha: .25),
                                    paletteFor(
                                      area,
                                    ).ground.withValues(alpha: 0),
                                  ],
                                  stops: const [0, .35, 1],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Bushes across the seam hide the picture's top
                        // edge under the painted road.
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: AreaScenePainter(
                                area,
                                layout,
                                seamOnly: true,
                              ),
                            ),
                          ),
                        ),
                        // A short stretch of road from stage 10 up to where
                        // the painted road begins, so the path is unbroken.
                        if (layout.nodes[10] != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _SeamRoadPainter(
                                  // The painted road starts at stage 10 but
                                  // is hidden under the illustration below
                                  // the seam; redraw that stretch on top.
                                  points: layout.trail
                                      .takeWhile((p) => p.dy >= painted - 72)
                                      .toList(),
                                  palette: paletteFor(area),
                                ),
                              ),
                            ),
                          ),
                      ],
                      // Water sparkles, drifting particles and small
                      // creatures over the static map (paused off screen and
                      // with reduced motion).
                      Positioned.fill(
                        child: MapAnimationLayer(
                          spec: spec,
                          mapSize: Size(bounds.maxWidth, layout.height),
                          viewport: viewport,
                          enabled:
                              appActive &&
                              !widget.reduceMotion &&
                              !MediaQuery.disableAnimationsOf(context),
                        ),
                      ),
                      if (allCleared)
                        Positioned(
                          top: 2,
                          left: 8,
                          right: 8,
                          height: 52,
                          // A light card keeps the line readable on the
                          // dark areas (deep sea, neon town, space), and the
                          // fixed break stops a name from splitting mid-word.
                          // It fits in the sky above the last stage's stars.
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0xF2FFFBEF),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x33000000),
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    nextArea == null
                                        ? '1,000ステージ踏破！\nまた遊びにきてね'
                                        : 'このエリアを踏破！\n次は「${nextArea.name}」へ',
                                    key: const ValueKey('stage-area-complete'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      height: 1.3,
                                      color: Color(0xFF28543C),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      for (final entry in layout.nodes.entries)
                        Positioned(
                          left: markerLeft(entry.value),
                          top: entry.value.dy - 32,
                          width: markerWidth,
                          height: markerHeight,
                          child: Transform.scale(
                            scale: markerScale,
                            child: _StageButton(
                              stage: forestStages[entry.key - 1],
                              current: entry.key == widget.journey.frontier,
                              unlocked: widget.journey.unlocked(entry.key),
                              onPressed: () => widget.onSelect(entry.key),
                            ),
                          ),
                        ),
                      // Earned stars go on a layer above every marker, so the
                      // next stage's button never hides them where stages sit
                      // close together (the original map under stages 1-10).
                      for (final entry in layout.nodes.entries)
                        if (widget.journey.unlocked(entry.key) &&
                            (widget.journey.stars[entry.key] ?? 0) > 0)
                          Positioned(
                            left: markerLeft(entry.value),
                            top: entry.value.dy - 32,
                            width: markerWidth,
                            height: markerHeight,
                            child: IgnorePointer(
                              child: Transform.scale(
                                scale: markerScale,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned(
                                      top: -14,
                                      left: 4,
                                      child: _StarBadge(
                                        count: widget.journey.stars[entry.key]!,
                                        animate:
                                            entry.key ==
                                            (widget.journey.cleared ==
                                                    forestStages.length
                                                ? forestStages.length
                                                : widget.journey.frontier - 1),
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
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: widget.onNormalModes,
              style: OutlinedButton.styleFrom(
                backgroundColor: const Color(0xF5FFF9E7),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('3文字・4文字・5文字をえらぶ', maxLines: 1),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Earned stars on a soft light backing so they read on any scenery.
class _StarBadge extends StatelessWidget {
  final int count;
  final bool animate;
  const _StarBadge({required this.count, this.animate = false});
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xD9FFFBEF),
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [
        BoxShadow(
          color: Color(0x33442D1D),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(3, 4, 3, 1),
      child: StageStars(count: count, animate: animate, size: 18),
    ),
  );
}

class _StageButton extends StatelessWidget {
  final ForestStage stage;
  final bool current, unlocked;
  final VoidCallback onPressed;
  const _StageButton({
    required this.stage,
    required this.current,
    required this.unlocked,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) {
    final palette = const [
      Color(0xFF7368EB),
      Color(0xFF7268E8),
      Color(0xFF7469E8),
      Color(0xFF7569E7),
    ];
    final color = unlocked
        ? palette[(stage.id - 1) % palette.length]
        : const Color(0xFF9FA9AB);
    return SizedBox(
      width: _ForestStageMapState.markerWidth,
      height: _ForestStageMapState.markerHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 8,
            left: 10,
            child: Semantics(
              label:
                  'ステージ${stage.id}、${unlocked
                      ? current
                            ? '挑戦できます'
                            : '再挑戦できます'
                      : 'まだ開いていません'}',
              child: PressFeedback(
                enabled: unlocked,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      const BoxShadow(
                        color: Color(0xFFD79822),
                        offset: Offset(0, 7),
                      ),
                      BoxShadow(
                        color: const Color(0xFF4C563A).withValues(alpha: .28),
                        blurRadius: 7,
                        offset: const Offset(0, 8),
                      ),
                      if (current)
                        const BoxShadow(
                          color: Color(0xAAFFF1AC),
                          blurRadius: 24,
                          spreadRadius: 9,
                        ),
                    ],
                  ),
                  child: ElevatedButton(
                    key: ValueKey('stage-${stage.id}'),
                    onPressed: unlocked ? onPressed : null,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      elevation: 0,
                      disabledBackgroundColor: Colors.transparent,
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: const CircleBorder(),
                    ),
                    child: Ink(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: current
                              ? const Color(0xFFFFE5A0)
                              : const Color(0xFFFFF4D8),
                          width: current ? 5 : 4,
                        ),
                        gradient: RadialGradient(
                          center: const Alignment(-.35, -.55),
                          radius: 1.3,
                          colors: [
                            Color.lerp(color, Colors.white, .6)!,
                            color,
                            Color.lerp(color, const Color(0xFF665039), .45)!,
                          ],
                        ),
                      ),
                      child: SizedBox.expand(
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned(
                              top: 6,
                              left: 12,
                              right: 12,
                              height: 7,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  color: Colors.white.withValues(alpha: .44),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${stage.id}',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    height: 1,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    shadows: [
                                      Shadow(
                                        color: Color(0xFF403595),
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (!unlocked)
                              const Positioned(
                                bottom: 1,
                                child: Icon(
                                  Icons.lock_rounded,
                                  size: 11,
                                  color: Color(0xFF4E5F4A),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Joins the illustrated stage 10 to the painted road above it. The stretch
/// fades out toward stage 10 so it blends into the illustration's own path.
class _SeamRoadPainter extends CustomPainter {
  final List<Offset> points;
  final AreaPalette palette;
  _SeamRoadPainter({required this.points, required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    var top = points.first.dy, bottom = points.first.dy;
    for (final p in points) {
      top = p.dy < top ? p.dy : top;
      bottom = p.dy > bottom ? p.dy : bottom;
    }
    final bounds = Rect.fromLTRB(0, top, size.width, bottom);
    Paint stroke(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [color.withValues(alpha: 0), color, color],
        stops: const [0, .3, 1],
      ).createShader(bounds);
    canvas.drawPath(path, stroke(40, palette.trailEdge));
    canvas.drawPath(path, stroke(33, palette.trail));
  }

  @override
  bool shouldRepaint(_SeamRoadPainter old) =>
      old.points != points || old.palette != palette;
}
