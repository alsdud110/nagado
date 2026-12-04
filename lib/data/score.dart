import 'dart:math' as math;

import 'models.dart';

/// 감점 이유.
enum Reason { rain, pop, cold, hot, dust, wind, uv, pollen, humid }

class Penalty {
  const Penalty(this.reason, this.points);
  final Reason reason;
  final int points;
}

/// 점수 구간.
enum Grade {
  great('나가자!'),
  good('괜찮아요'),
  meh('애매해요'),
  stay('웬만하면 집'),
  home('오늘은 집');

  const Grade(this.label);
  final String label;

  static Grade of(int score) => score >= 80
      ? great
      : score >= 60
          ? good
          : score >= 40
              ? meh
              : score >= 20
                  ? stay
                  : home;
}

class ScoreResult {
  const ScoreResult({required this.score, required this.penalties, required this.dustGrade, required this.feelsLike});

  final int score;

  /// 큰 감점부터 정렬.
  final List<Penalty> penalties;

  /// 0 좋음 · 1 보통 · 2 나쁨 · 3 매우나쁨 (PM10·PM2.5 중 나쁜 쪽).
  /// 둘 다 측정값이 없으면 null — 감점하지 않고 '측정 없음'으로 보여 준다.
  final int? dustGrade;
  final int feelsLike;

  Grade get grade => Grade.of(score);
}

class BestWindow {
  const BestWindow(this.startHour, this.endHour, this.average);
  final int startHour;

  /// 끝나는 시각(포함하지 않음). 예: 15~17시면 17.
  final int endHour;
  final int average;
}

class Tip {
  const Tip(this.label);
  final String label;
}

const dustGradeLabels = ['좋음', '보통', '나쁨', '매우나쁨'];
const dustUnknownLabel = '측정 없음';

/// PM10·PM2.5 중 나쁜 쪽 등급. 한쪽만 있으면 그 값으로, 둘 다 없으면 null.
int? dustGradeOf(int? pm10, int? pm25) {
  final g10 = pm10 == null ? null : pm10Grade(pm10);
  final g25 = pm25 == null ? null : pm25Grade(pm25);
  if (g10 == null) return g25;
  if (g25 == null) return g10;
  return math.max(g10, g25);
}
const uvLevelLabels = ['낮음', '보통', '높음', '매우높음', '위험'];

/// 환경부 PM2.5 등급 기준.
int pm25Grade(int v) => v <= 15 ? 0 : v <= 35 ? 1 : v <= 75 ? 2 : 3;

/// 환경부 PM10 등급 기준.
int pm10Grade(int v) => v <= 30 ? 0 : v <= 80 ? 1 : v <= 150 ? 2 : 3;

/// 기상청 자외선지수 단계.
int uvLevel(int u) => u <= 2 ? 0 : u <= 5 ? 1 : u <= 7 ? 2 : u <= 10 ? 3 : 4;

/// 기상청 체감온도(겨울철) 식. 10℃ 이하, 풍속 1.3m/s 초과일 때만 적용.
double feelsLike(double t, double windMs) {
  final v = windMs * 3.6;
  if (t > 10 || v <= 4.8) return t;
  final p = math.pow(v, 0.16);
  return 13.12 + 0.6215 * t - 11.37 * p + 0.3965 * t * p;
}

/// "나가도 돼?" 점수 계산기. 100점에서 감점한다.
class OutingScore {
  const OutingScore._();

  static ScoreResult at(DayConditions c, int i, [Sensitivity s = const Sensitivity()]) {
    final h = c.hours[i];
    final penalties = <Penalty>[];
    void pen(Reason r, num v, [bool boosted = false]) {
      final p = (boosted ? v * 1.4 : v).round();
      if (p > 0) penalties.add(Penalty(r, p));
    }

    if (h.precip) {
      pen(Reason.rain, 50);
    } else {
      pen(Reason.pop, h.pop >= 60 ? 30 : h.pop >= 30 ? 12 : 0);
    }
    final feel = feelsLike(h.temp, h.wind);
    if (feel < 15) pen(Reason.cold, math.min(50, (15 - feel) * 2), s.cold);
    if (h.temp > 24) pen(Reason.hot, math.min(55, (h.temp - 24) * 5), s.heat);
    final dg = dustGradeOf(h.pm10, h.pm25);
    if (dg != null) pen(Reason.dust, const [0, 5, 25, 45][dg], s.dust);
    pen(Reason.wind, h.wind >= 14 ? 30 : h.wind >= 9 ? 15 : 0);
    pen(Reason.uv, const [0, 0, 5, 10, 15][uvLevel(h.uv)]);
    pen(Reason.pollen, switch (c.pollen) { PollenLevel.high => 10, PollenLevel.veryHigh => 18, _ => 0 }, s.pollen);
    if (h.temp >= 25 && h.humidity >= 85) pen(Reason.humid, 8);

    penalties.sort((a, b) => b.points.compareTo(a.points));
    final total = penalties.fold<int>(0, (a, p) => a + p.points);
    return ScoreResult(
      score: (100 - total).clamp(0, 100),
      penalties: penalties,
      dustGrade: dg,
      feelsLike: feel.round(),
    );
  }

  static List<int> allScores(DayConditions c, [Sensitivity s = const Sensitivity()]) =>
      [for (var i = 0; i < c.hours.length; i++) at(c, i, s).score];

  /// [from] 이후 연속 2시간 평균이 가장 높은 구간.
  static BestWindow bestWindow(DayConditions c, List<int> scores, int from) {
    var best = from;
    var bestAvg = -1.0;
    for (var i = from; i < scores.length - 1; i++) {
      final a = (scores[i] + scores[i + 1]) / 2;
      if (a > bestAvg) {
        bestAvg = a;
        best = i;
      }
    }
    if (bestAvg < 0) {
      return BestWindow(c.hours[from].hour, c.hours[from].hour + 1, scores[from]);
    }
    return BestWindow(c.hours[best].hour, c.hours[best + 1].hour + 1, bestAvg.round());
  }

  /// 3시간 안에 비가 오기 시작하면 몇 시간 뒤인지. 없거나 이미 오는 중이면 null.
  static int? rainSoon(DayConditions c, int i) {
    if (c.hours[i].precip) return null;
    for (var k = 1; k <= 3 && i + k < c.hours.length; k++) {
      final h = c.hours[i + k];
      if (h.precip || h.pop >= 60) return k;
    }
    return null;
  }

  static String headline(DayConditions c, int i, ScoreResult r) {
    final soon = rainSoon(c, i);
    if (soon != null) return '$soon시간 뒤 비가 와요. 짧게만 다녀오세요';
    if (r.score >= 85) return '딱 좋은 날씨예요. 지금 나가세요!';
    if (r.penalties.isEmpty) return '무난한 날씨예요';
    return switch (r.penalties.first.reason) {
      Reason.rain => '지금 비가 와요. 우산 없인 무리예요',
      Reason.pop => '비 올 수도 있어요. 작은 우산 챙겨요',
      Reason.cold => '꽤 추워요. 두꺼운 겉옷 필수',
      Reason.hot => '너무 더워요. 그늘로만 다니세요',
      Reason.dust => '공기가 안 좋아요. 마스크 꼭 쓰세요',
      Reason.wind => '바람이 세요. 체감온도가 더 낮아요',
      Reason.uv => '햇빛이 강해요. 선크림 바르고 나가요',
      Reason.pollen => '꽃가루가 많아요. 비염 있으면 조심',
      Reason.humid => '후덥지근해요. 물 챙기세요',
    };
  }

  static List<Tip> tips(DayConditions c, int i, ScoreResult r) {
    final h = c.hours[i];
    final upcoming = c.hours.skip(i).take(4);
    return [
      if (h.precip || h.pop >= 30 || upcoming.any((x) => x.precip || x.pop >= 60)) const Tip('우산'),
      if ((r.dustGrade ?? 0) >= 2) const Tip('KF94 마스크'),
      if (uvLevel(h.uv) >= 2) const Tip('선크림'),
      if (r.feelsLike < 8) const Tip('목도리'),
      if (h.temp >= 30) const Tip('물'),
      if (c.pollen == PollenLevel.high || c.pollen == PollenLevel.veryHigh) const Tip('꽃가루 주의'),
    ];
  }
}
