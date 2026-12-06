import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/ui/korean.dart';

/// 좁은 폭에서 그렸을 때 각 줄의 글자(보이지 않는 문자 제외).
List<String> linesOf(String text, double width) {
  final tp = TextPainter(text: TextSpan(text: text, style: const TextStyle(fontSize: 10)), textDirection: TextDirection.ltr)..layout(maxWidth: width);
  final out = <String>[];
  var offset = 0;
  while (offset < text.length) {
    final r = tp.getLineBoundary(TextPosition(offset: offset));
    out.add(text.substring(r.start, r.end).replaceAll('⁠', '').trim());
    if (r.end <= offset) break;
    offset = r.end;
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('한글은 단어 중간에서 줄이 바뀌지 않는다', () {
    const s = '집, 회사처럼 자주 있는 곳을 골라 주세요. 나중에 바꿀 수 있어요.';
    final words = s.split(' ').toSet();
    for (final w in [60.0, 90.0, 130.0]) {
      for (final line in linesOf(keepWords(s), w)) {
        for (final piece in line.split(' ')) {
          expect(words, contains(piece), reason: '폭 $w 에서 "$piece" 가 잘렸다');
        }
      }
    }
  });
}
