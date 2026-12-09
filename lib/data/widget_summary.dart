import 'models.dart';
import 'score.dart';

/// 홈 화면 위젯(정사각형 1안)에 보여 줄 내용.
///
/// 위젯은 앱을 열 때만 데이터를 받으므로, 지금부터 오늘 끝까지 **시간마다 미리 계산해** 넘긴다.
/// 위젯(네이티브)은 지금 시각에 맞는 칸을 골라 그린다. 그래서 앱을 안 열어도 15시가 지나면
/// '15시부터 비'가 '지금 비'로 바뀐다(오늘 안에서만).
///
/// 점수 아래 두 줄은 나쁜 것만 우선순위대로 채운다: 비 → 꽃가루 → 자외선 → 기온·미세먼지.

/// 줄 색. 위젯 스타일(종이·유리)마다 실제 색은 네이티브에서 정한다.
enum WidgetTone {
  /// 흐린 보조 글자.
  muted,

  /// 비.
  rain,

  /// 주의(꽃가루·자외선 높음).
  warn,

  /// 위험(꽃가루·자외선 매우높음 이상).
  danger,
}

/// 줄 앞 아이콘.
enum WidgetIcon { none, rain, pollen, uv }

class WidgetLine {
  const WidgetLine(this.text, {this.tone = WidgetTone.muted, this.icon = WidgetIcon.none, this.bold = false, this.accent});

  final String text;
  final WidgetTone tone;
  final WidgetIcon icon;
  final bool bold;

  /// [text] 맨 앞에서 [tone] 색으로 칠할 부분(예: '15시부터 비'). null 이면 줄 전체가 [tone] 색.
  final String? accent;

  Map<String, Object?> toJson() => {
        't': text,
        'tone': tone.name,
        'icon': icon.name,
        'b': bold,
        'a': ?accent,
      };

  @override
  String toString() => text;
}

/// 한 시각의 위젯 내용.
class WidgetSnapshot {
  const WidgetSnapshot({required this.hour, required this.score, required this.grade, required this.lines});

  final int hour;
  final int score;
  final Grade grade;
  final List<WidgetLine> lines;

  Map<String, Object?> toJson() => {
        'h': hour,
        's': score,
        'g': grade.index,
        'gl': grade.label,
        'lines': [for (final l in lines) l.toJson()],
      };
}

/// 지금부터 오늘 마지막 시간까지의 위젯 내용.
List<WidgetSnapshot> widgetSnapshots(DayConditions c, [Sensitivity s = const Sensitivity()]) => [
      for (var i = c.nowIndex; i < c.hours.length; i++)
        () {
          final r = OutingScore.at(c, i, s);
          return WidgetSnapshot(hour: c.hours[i].hour, score: r.score, grade: Grade.of(r.score), lines: widgetLines(c, i, r));
        }(),
    ];

String rainMmLabel(double? v) {
  if (v == null || v <= 0) return '';
  return v < 1 ? '1mm 미만' : '${v.round()}mm';
}

/// [i]번째 시간 기준 두 줄.
List<WidgetLine> widgetLines(DayConditions c, int i, ScoreResult r) {
  final h = c.hours[i];
  final temp = '${h.temp.round()}°';
  final dust = r.dustGrade == null ? null : '미세먼지 ${dustGradeLabels[r.dustGrade!]}';

  // 비: 지금 오는 중이면 그치는 때, 아니면 오늘 안에 오는 첫 시간(PTY 또는 강수확률 60% 이상).
  WidgetLine? rain;
  String? rainDetail;
  if (h.precip) {
    final end = c.hours.indexWhere((x) => !x.precip, i + 1);
    final mm = rainMmLabel(h.rainMm);
    rain = WidgetLine(mm.isEmpty ? '지금 비' : '지금 비 · 시간당 $mm', tone: WidgetTone.rain, icon: WidgetIcon.rain, bold: true, accent: '지금 비');
    rainDetail = [if (end != -1) '${c.hours[end].hour}시 그침', temp, if (end == -1 && dust != null) dust].join(' · ');
  } else {
    final start = c.hours.indexWhere((x) => x.precip || x.pop >= 60, i + 1);
    if (start != -1) {
      final s = c.hours[start];
      final mm = rainMmLabel(s.rainMm);
      final head = '${s.hour}시부터 비';
      rain = WidgetLine(mm.isEmpty ? head : '$head · $mm', tone: WidgetTone.rain, icon: WidgetIcon.rain, bold: true, accent: head);
      final end = c.hours.indexWhere((x) => !x.precip && x.pop < 60, start + 1);
      rainDetail = ['강수확률 ${s.pop}%', if (end != -1) '${c.hours[end].hour}시 그침'].join(' · ');
    }
  }

  // 꽃가루·자외선: 높음 이상만.
  final pollenBad = c.pollen == PollenLevel.high || c.pollen == PollenLevel.veryHigh;
  final uvl = uvLevel(h.uv);
  final uvBad = uvl >= 2;
  final danger = c.pollen == PollenLevel.veryHigh || uvl >= 3;
  WidgetLine? others;
  if (pollenBad || uvBad) {
    final parts = [if (pollenBad) '꽃가루 ${c.pollen.label}', if (uvBad) '자외선 ${uvLevelLabels[uvl]}'];
    others = WidgetLine(
      parts.join(' · '),
      tone: danger ? WidgetTone.danger : WidgetTone.warn,
      icon: pollenBad ? WidgetIcon.pollen : WidgetIcon.uv,
      bold: true,
    );
  }

  if (rain != null) {
    return [rain, others ?? WidgetLine(rainDetail!)];
  }
  if (others != null) {
    return [others, WidgetLine('$temp · 비 소식 없음')];
  }
  return [
    const WidgetLine('오늘 비 소식 없음'),
    WidgetLine([temp, ?dust].join(' · ')),
  ];
}
