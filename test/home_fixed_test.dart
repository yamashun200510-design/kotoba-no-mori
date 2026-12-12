import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kotoba_no_mori/main.dart';
import 'package:kotoba_no_mori/game.dart';
import 'app_launch.dart';

void main() {
  for (final size in const [Size(320, 568), Size(390, 640), Size(390, 844)]) {
    testWidgets('$size のホームはスクロールせず、ウサギの頭も切れない', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      final p = Progress(mode: 3, reduceMotion: true)
        ..welcomeSeen = true
        ..loginDate = Progress.dayKey(DateTime.now())
        ..loginDay = 1;
      SharedPreferences.setMockInitialValues({'forest_progress': p.encode()});
      await tester.pumpWidget(const ForestApp());
      await enterPastTitle(tester);
      await tester.pumpAndSettle();

      final home = find.byKey(const ValueKey('fixed-home'));
      expect(home, findsOneWidget);
      expect(
        find.ancestor(of: home, matching: find.byType(Scrollable)),
        findsNothing,
      );
      // Everything on the home screen is inside the visible screen.
      for (final key in ['home-play-signpost', 'home-menu-ことばの招待状']) {
        final rect = tester.getRect(find.byKey(ValueKey(key)));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      // The rabbit is drawn whole: its box sits below the tagline ribbon.
      final rabbit = tester.getRect(
        find.byKey(const ValueKey('home-mascot')),
      );
      final ribbon = tester.getRect(find.text('ゆっくり、ひとことば。'));
      expect(rabbit.top, greaterThanOrEqualTo(ribbon.bottom));
      expect(rabbit.height, greaterThan(30));
    });
  }
}
