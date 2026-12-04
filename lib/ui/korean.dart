/// 받침에 따라 조사를 고른다. 예: josa('부산', '을', '를') → '부산을'.
String josa(String word, String withBatchim, String withoutBatchim) {
  if (word.isEmpty) return word;
  final code = word.codeUnitAt(word.length - 1);
  if (code < 0xAC00 || code > 0xD7A3) return '$word$withoutBatchim';
  final hasBatchim = (code - 0xAC00) % 28 != 0;
  return '$word${hasBatchim ? withBatchim : withoutBatchim}';
}
