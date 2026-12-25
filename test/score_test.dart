import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/models.dart';
import 'package:nagado/data/places.dart';
import 'package:nagado/data/sample_data.dart';
import 'package:nagado/data/score.dart';
import 'package:nagado/ui/korean.dart';

void main() {
  int scoreOf(SampleScenario s) {
    final c = sampleConditions(s, '강동구');
    return OutingScore.at(c, c.nowIndex).score;
  }

  test('scenario scores land in sensible grades', () {
    expect(Grade.of(scoreOf(SampleScenario.spring)), Grade.great);
    expect(scoreOf(SampleScenario.dust), lessThan(40));
    expect(scoreOf(SampleScenario.heat), lessThan(40));
    expect(scoreOf(SampleScenario.cold), lessThan(40));
  });

  test('rain soon headline', () {
    final c = sampleConditions(SampleScenario.rain, '강동구');
    final r = OutingScore.at(c, c.nowIndex);
    expect(OutingScore.headline(c, c.nowIndex, r), startsWith('2시간 뒤 비가 와요'));
  });

  test('안내 문장은 막연한 말 대신 실제 값을 말한다', () {
    final cold = sampleConditions(SampleScenario.cold, '강동구');
    final r = OutingScore.at(cold, cold.nowIndex);
    expect(OutingScore.headline(cold, cold.nowIndex, r), '체감 ${r.feelsLike}℃예요. 두꺼운 겉옷을 입으세요');
    final dust = sampleConditions(SampleScenario.dust, '강동구');
    expect(OutingScore.headline(dust, dust.nowIndex, OutingScore.at(dust, dust.nowIndex)), contains('단계예요'));
  });

  test('best window never points to the past', () {
    for (final s in SampleScenario.values) {
      final c = sampleConditions(s, 'x');
      final scores = OutingScore.allScores(c);
      final b = OutingScore.bestWindow(c, scores, c.nowIndex);
      expect(b.startHour, greaterThanOrEqualTo(c.now.hour));
    }
  });

  test('sensitivity increases the penalty', () {
    final c = sampleConditions(SampleScenario.dust, 'x');
    final base = OutingScore.at(c, c.nowIndex).score;
    final sens = OutingScore.at(c, c.nowIndex, const Sensitivity(dust: true)).score;
    expect(sens, lessThan(base));
  });

  test('dust grade with missing values', () {
    expect(dustGradeOf(null, null), isNull);
    expect(dustGradeOf(160, null), 3, reason: '한쪽만 있으면 그 값으로');
    expect(dustGradeOf(null, 40), 2);
    expect(dustGradeOf(20, 40), 2, reason: '둘 다 있으면 나쁜 쪽');
  });

  test('missing dust gives no penalty and unknown grade', () {
    HourPoint hp({int? pm10, int? pm25}) => HourPoint(
        hour: 12, temp: 20, pop: 0, precip: false, wind: 1, humidity: 50, pm10: pm10, pm25: pm25, uv: 0);
    DayConditions day(HourPoint h) => DayConditions(
        placeName: 'x', hours: [h], nowIndex: 0, sunsetMinutes: 1080, pollen: PollenLevel.low,
        fetchedAt: DateTime(2026, 12, 4));
    final r = OutingScore.at(day(hp()), 0, const Sensitivity(dust: true));
    expect(r.dustGrade, isNull);
    expect(r.penalties.where((p) => p.reason == Reason.dust), isEmpty);
    expect(OutingScore.tips(day(hp()), 0, r).map((t) => t.label), isNot(contains('KF94 마스크')));
    expect(OutingScore.at(day(hp(pm25: 80)), 0).dustGrade, 3);
  });

  test('KMA grid for Gangdong-gu', () {
    expect(kmaGrid(37.5301, 127.1238), (62, 126));
    expect(kmaGrid(37.5735, 126.9790), (60, 127)); // 종로구
  });

  test('josa', () {
    expect(josa('부산', '을', '를'), '부산을');
    expect(josa('강동구', '을', '를'), '강동구를');
  });

  test('등급 문구는 그 등급 후보 중 하나이고, 같은 날 같은 점수면 같다', () {
    final day = DateTime(2026, 12, 6);
    for (var score = 0; score <= 100; score++) {
      final g = Grade.of(score);
      expect(g.phrases, contains(g.phrase(score, day)));
      expect(g.phrase(score, day), g.phrase(score, day.add(const Duration(hours: 5))));
    }
    expect(Grade.values.expand((g) => g.phrases).length, greaterThanOrEqualTo(20));
  });

  test('옷차림: 체감온도 경계', () {
    expect(OutingScore.outfit(28), '민소매·반바지');
    expect(OutingScore.outfit(27), '반팔·얇은 셔츠');
    expect(OutingScore.outfit(12), '자켓·가디건');
    expect(OutingScore.outfit(5), '코트·히트텍');
    expect(OutingScore.outfit(4), '패딩·두꺼운 코트');
    expect(OutingScore.outfit(-10), '패딩·두꺼운 코트');
  });
}
