import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kotoba_no_mori/main.dart';
import 'package:kotoba_no_mori/game.dart';
import 'package:kotoba_no_mori/stage_journey.dart';
import 'app_launch.dart';

void main() {
  testWidgets('はずれのあとに正解しても、初回クリアの20コインが表示される', (tester) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    final p = Progress(mode: 3, reduceMotion: true)
      ..welcomeSeen = true
      ..loginDate = Progress.dayKey(DateTime.now())
      ..loginDay = 1;
    SharedPreferences.setMockInitialValues({'forest_progress': p.encode()});
    await tester.pumpWidget(const ForestApp());
    await enterPastTitle(tester);
    await tester.pumpAndSettle();
    final dynamic app = tester.state(find.byType(ForestApp));
    app.go('ステージマップ');
    await tester.pumpAndSettle();
    expect(app.openStage(1), isTrue);
    await tester.pumpAndSettle();
    final StageSession session = app.invitation as StageSession;
    final answer = session.stage.answer;
    final wrong = answer == 'すいか' ? 'りんご' : 'すいか';

    app.input.text = wrong;
    app.submit();
    await tester.pumpAndSettle();
    expect(session.won, isFalse);
    expect((app.progress as Progress).coins, 0);

    app.input.text = answer;
    app.submit();
    await tester.pumpAndSettle();
    expect(session.won, isTrue);
    expect((app.progress as Progress).coins, 20);
    expect(session.clearRewardAmount, 20);
    expect(find.textContaining('＋20 コイン'), findsWidgets);
    expect(find.text('今日はこのステージの報酬を受け取り済みです'), findsNothing);
  });
}
