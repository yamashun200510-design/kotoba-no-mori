import 'package:flutter_test/flutter_test.dart';
import 'package:kotoba_no_mori/kana_keyboard.dart';

void main() {
  test('答えにない文字だけを灰色にする', () {
    expect(absentKana('さくら', ['すいか']), {'す', 'い', 'か'});
    expect(absentKana('さくら', ['さらだ']), {'だ'});
  });

  test('多すぎて×になった文字は、答えにあるので灰色にしない', () {
    // さ appears once in the answer: the second さ is ×, but さ is found.
    expect(absentKana('さくら', ['ささみ']), {'み'});
  });

  test('文字数が違う古い記録は無視する', () {
    expect(absentKana('さくら', ['すいかわり']), isEmpty);
  });
}
