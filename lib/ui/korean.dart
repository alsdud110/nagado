/// 받침에 따라 조사를 고른다. 예: josa('부산', '을', '를') → '부산을'.
String josa(String word, String withBatchim, String withoutBatchim) {
  if (word.isEmpty) return word;
  final code = word.codeUnitAt(word.length - 1);
  if (code < 0xAC00 || code > 0xD7A3) return '$word$withoutBatchim';
  final hasBatchim = (code - 0xAC00) % 28 != 0;
  return '$word${hasBatchim ? withBatchim : withoutBatchim}';
}

/// 한글이 단어 중간에서 줄바뀌지 않게, 띄어쓰기가 아닌 글자 사이마다 '줄 안 바꿈'(U+2060, 보이지 않음)을 넣는다.
/// Flutter 는 한글을 글자 단위로 줄바꿈하고 CSS 의 word-break: keep-all 같은 설정이 없다.
/// 넣은 문자는 화면에 안 보이지만 문자열은 달라지므로, find.text 로 찾는 짧은 이름표에는 쓰지 않는다.
String keepWords(String s) => s.replaceAllMapped(RegExp(r'(?<=\S)(?=\S)'), (_) => '⁠');
