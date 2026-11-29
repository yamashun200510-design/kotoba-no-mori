import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kotoba_no_mori/map_animation.dart';
import 'package:kotoba_no_mori/stage_areas.dart';
import 'package:kotoba_no_mori/stage_layout.dart';

ForestArea area(int n) => forestAreas[n - 1];

void main() {
  test('漂う粒はテーマ・季節ごとに決まる', () {
    expect(driftFor(area(1)), DriftKind.petals); // 春
    expect(driftFor(area(7)), DriftKind.fireflies); // 夏
    expect(driftFor(area(15)), DriftKind.leaves); // 秋
    expect(driftFor(area(20)), DriftKind.snow); // 冬
    expect(driftFor(area(16)), DriftKind.bubbles); // 深海
    expect(driftFor(area(24)), DriftKind.twinkle); // 宇宙
    expect(driftFor(area(12)), DriftKind.steam); // 温泉
    expect(driftFor(area(13)), DriftKind.sand); // 砂漠
    for (final a in forestAreas) {
      expect(driftFor(a), isNot(DriftKind.none), reason: a.name);
    }
  });

  test('仮の風景から水辺・道・生き物の設定を作る', () {
    for (final a in forestAreas) {
      final layout = layoutArea(a, 360);
      final spec = placeholderAnimationSpec(a, layout);
      final kinds = spec.water.map((w) => w.kind).toSet();
      if (a.road == RoadStyle.riverside) {
        expect(kinds, contains(WaterKind.river), reason: a.name);
      }
      if (a.theme == AreaTheme.seaside) {
        expect(kinds, contains(WaterKind.sea), reason: a.name);
      }
      expect(spec.road, isNotEmpty, reason: a.name);
      for (final p in [...spec.road, for (final w in spec.water) ...w.path]) {
        expect(p.dx, inInclusiveRange(0, 1), reason: a.name);
        expect(p.dy, inInclusiveRange(0, 1), reason: a.name);
      }
      if (a.season == AreaSeason.winter) {
        expect(spec.butterflies, isFalse, reason: a.name);
        expect(spec.fishJumps, isFalse, reason: a.name);
      }
    }
    // Area 1: the original map's waterfall and two pools, inside its part.
    final layout = layoutArea(area(1), 360);
    final spec = placeholderAnimationSpec(area(1), layout);
    final legacyTop = (layout.height - layout.legacyHeight) / layout.height;
    expect(
      spec.water.where((w) => w.kind == WaterKind.waterfall),
      hasLength(1),
    );
    expect(spec.water.where((w) => w.kind == WaterKind.pond), hasLength(2));
    for (final w in spec.water) {
      expect(w.area.top, greaterThanOrEqualTo(legacyTop));
    }
    expect(spec.butterflies, isTrue);
    // No fish leaping in the deep sea or in the clouds of heaven.
    expect(
      placeholderAnimationSpec(area(16), layoutArea(area(16), 360)).fishJumps,
      isFalse,
    );
    expect(
      placeholderAnimationSpec(area(21), layoutArea(area(21), 360)).fishJumps,
      isFalse,
    );
  });

  test('画面に映っている区画だけを計算する', () {
    const map = Size(360, 4000);
    expect(visibleCells(const Rect.fromLTWH(0, 1000, 360, 600), map).toList(), [
      (0, 2),
      (0, 3),
    ]);
    expect(visibleCells(const Rect.fromLTWH(0, 5000, 360, 600), map), isEmpty);
    // Wide maps (horizontal scrolling) cull columns too.
    expect(
      visibleCells(
        const Rect.fromLTWH(500, 0, 360, 400),
        const Size(1440, 1920),
      ).toList(),
      [(1, 0)],
    );
  });

  test('光る動きはゆっくりで、強い点滅にならない', () {
    var lo = 1.0, hi = 0.0, worstStep = 0.0;
    var previous = glowAlpha(0, 1);
    for (var i = 1; i < 24 * 20; i++) {
      final a = glowAlpha(i / 24, 1);
      lo = a < lo ? a : lo;
      hi = a > hi ? a : hi;
      final step = (a - previous).abs();
      worstStep = step > worstStep ? step : worstStep;
      previous = a;
    }
    expect(lo, greaterThan(0.1));
    expect(hi - lo, lessThanOrEqualTo(.45));
    expect(worstStep, lessThan(.03), reason: '1コマごとの明るさの変化が小さい');
    expect(animationFps, lessThanOrEqualTo(30));
  });

  test('全エリアの動きを描いてもエラーにならない', () {
    for (final a in forestAreas) {
      final layout = layoutArea(a, 360);
      final spec = placeholderAnimationSpec(a, layout);
      for (final t in [0.0, 3.7, 12.2]) {
        for (final top in [0.0, layout.height - 700]) {
          final recorder = ui.PictureRecorder();
          MapAnimationPainter(
            spec,
            time: ValueNotifier(t),
            viewport: ValueNotifier(Rect.fromLTWH(0, top, 360, 700)),
          ).paint(Canvas(recorder), Size(360, layout.height));
          recorder.endRecording().dispose();
        }
      }
    }
  });

  group('レイヤーは見えている間だけ動く', () {
    const mapSize = Size(360, 2000);
    Future<void> pump(
      WidgetTester tester, {
      required Rect view,
      bool enabled = true,
      bool tickers = true,
    }) async {
      await tester.pumpWidget(
        TickerMode(
          enabled: tickers,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox.fromSize(
              size: mapSize,
              child: MapAnimationLayer(
                spec: placeholderAnimationSpec(
                  area(2),
                  layoutArea(area(2), 360),
                ),
                mapSize: mapSize,
                viewport: ValueNotifier(view),
                enabled: enabled,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('画面内なら動く', (tester) async {
      await pump(tester, view: const Rect.fromLTWH(0, 0, 360, 700));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('動きを減らす設定では止まる', (tester) async {
      await pump(
        tester,
        view: const Rect.fromLTWH(0, 0, 360, 700),
        enabled: false,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.byType(CustomPaint), findsNothing);
    });

    testWidgets('マップが画面外なら止まる', (tester) async {
      await pump(tester, view: const Rect.fromLTWH(0, 3000, 360, 700));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('画面が裏にある（TickerMode無効）なら止まる', (tester) async {
      await pump(
        tester,
        view: const Rect.fromLTWH(0, 0, 360, 700),
        tickers: false,
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}
