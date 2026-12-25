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
  great('나가자!', ['나가자!', '지금 나가기 좋아요', '오래 걸어도 괜찮아요', '산책하기 좋아요', '감점이 거의 없어요', '밖에서 놀기 좋아요']),
  good('괜찮아요', ['괜찮아요', '나가도 돼요', '무난한 날이에요', '걸을 만해요', '조금만 신경 쓰면 돼요', '볼일 보기 괜찮아요']),
  meh('애매해요', ['애매해요', '짧게는 괜찮아요', '꼭 필요할 때만 나가요', '시간을 골라서 나가요', '준비물 챙기면 괜찮아요', '한 시간 안쪽으로 다녀와요']),
  stay('웬만하면 집', ['웬만하면 집', '미룰 수 있으면 미뤄요', '오늘은 나가기 힘들어요', '나가면 고생해요', '급한 일만 다녀와요']),
  home('오늘은 집', ['오늘은 집', '집에 있는 게 나아요', '나갈 날이 아니에요', '오늘은 집에서 쉬어요', '내일 다시 확인해 봐요']);

  const Grade(this.label, this.phrases);

  /// 목록처럼 좁은 곳에 쓰는 짧은 이름.
  final String label;

  /// 점수 옆에 보여 줄 문구 후보. 첫 번째는 [label] 과 같다.
  final List<String> phrases;

  /// 점수와 날짜로 문구 하나를 고른다. 같은 날 같은 점수면 늘 같은 문구라 화면을 다시 그려도 바뀌지 않는다.
  String phrase(int score, DateTime day) => phrases[(score + day.day) % phrases.length];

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
    if (r.score >= 85) return '날씨가 좋아요. 지금 나가세요';
    if (r.penalties.isEmpty) return '무난한 날씨예요';
    // 막연한 '꽤·너무' 대신 그 시간의 실제 값을 말한다.
    final h = c.hours[i];
    return switch (r.penalties.first.reason) {
      Reason.rain => '지금 비가 와요. 우산 없이는 못 나가요',
      Reason.pop => '강수확률 ${h.pop}%예요. 작은 우산을 챙기세요',
      Reason.cold => '체감 ${r.feelsLike}℃예요. 두꺼운 겉옷을 입으세요',
      Reason.hot => '${h.temp.round()}℃예요. 그늘로 다니세요',
      Reason.dust => '미세먼지가 ${dustGradeLabels[r.dustGrade ?? 2]} 단계예요. KF94 마스크를 쓰세요',
      Reason.wind => '바람이 ${h.wind.round()}m/s예요. 체감온도는 더 낮아요',
      Reason.uv => '자외선이 ${uvLevelLabels[uvLevel(h.uv)]} 단계예요. 선크림을 바르세요',
      Reason.pollen => '꽃가루가 ${c.pollen.label} 단계예요. 비염이 있으면 마스크를 쓰세요',
      Reason.humid => '습도가 ${h.humidity}%예요. 물을 챙기세요',
    };
  }

  /// 체감온도별 옷차림(흔히 쓰는 기온별 옷차림표 기준).
  static String outfit(int feels) => switch (feels) {
        >= 28 => '민소매·반바지',
        >= 23 => '반팔·얇은 셔츠',
        >= 20 => '긴팔·얇은 가디건',
        >= 17 => '얇은 니트·맨투맨',
        >= 12 => '자켓·가디건',
        >= 9 => '트렌치코트·야상',
        >= 5 => '코트·히트텍',
        _ => '패딩·두꺼운 코트',
      };

  static List<Tip> tips(DayConditions c, int i, ScoreResult r) {
    final h = c.hours[i];
    final upcoming = c.hours.skip(i).take(4);
    return [
      if (h.precip || h.pop >= 30 || upcoming.any((x) => x.precip || x.pop >= 60)) const Tip('우산'),
      if ((r.dustGrade ?? 0) >= 2) const Tip('KF94 마스크'),
      if (uvLevel(h.uv) >= 2) const Tip('선크림'),
      if (r.feelsLike < 8) const Tip('목도리'),
      if (h.temp >= 30) const Tip('물'),
      // 미세먼지로 KF94 마스크가 이미 있으면 하나로 충분하다.
      if ((c.pollen == PollenLevel.high || c.pollen == PollenLevel.veryHigh) && (r.dustGrade ?? 0) < 2) const Tip('마스크'),
    ];
  }
}
