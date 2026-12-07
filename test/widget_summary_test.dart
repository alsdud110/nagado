import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/models.dart';
import 'package:nagado/data/score.dart';
import 'package:nagado/data/widget_summary.dart';

void main() {
  HourPoint hp(int hour, {double temp = 12, int pop = 0, bool precip = false, int uv = 0, double? mm}) => HourPoint(
        hour: hour, temp: temp, pop: pop, precip: precip, wind: 1, humidity: 50, pm10: 20, pm25: 10, uv: uv, rainMm: mm);

  DayConditions day(List<HourPoint> hours, {int now = 0, PollenLevel pollen = PollenLevel.low}) => DayConditions(
        placeName: '교2동', hours: hours, nowIndex: now, sunsetMinutes: 1050, pollen: pollen, fetchedAt: DateTime(2026, 4, 10, 9));

  List<String> linesAt(DayConditions c, [int? i]) {
    final idx = i ?? c.nowIndex;
    return widgetLines(c, idx, OutingScore.at(c, idx)).map((l) => l.text).toList();
  }

  test('나쁜 게 없으면 조용히: 비 소식 없음 + 기온·미세먼지', () {
    final c = day([for (var h = 9; h < 24; h++) hp(h, temp: 3)]);
    expect(linesAt(c), ['오늘 비 소식 없음', '3° · 미세먼지 좋음']);
  });

  test('곧 비: 시작 시각·강수량, 둘째 줄은 강수확률·그치는 때', () {
    final c = day([
      for (var h = 9; h < 15; h++) hp(h),
      hp(15, pop: 80, precip: true, mm: 3),
      hp(16, pop: 80, precip: true, mm: 2),
      hp(17, pop: 70, precip: true, mm: 1),
      for (var h = 18; h < 24; h++) hp(h, pop: 20),
    ]);
    expect(linesAt(c), ['15시부터 비 · 3mm', '강수확률 80% · 18시 그침']);
  });

  test('비 오는 중: 시간당 강수량과 그치는 때', () {
    final c = day([hp(9, precip: true, pop: 90, mm: 5, temp: 9), hp(10, precip: true, mm: 4), hp(11)]);
    expect(linesAt(c), ['지금 비 · 시간당 5mm', '11시 그침 · 9°']);
  });

  test('오늘 안에 안 그치면 둘째 줄은 기온·미세먼지', () {
    final c = day([hp(22, precip: true, mm: 2, temp: 11), hp(23, precip: true)]);
    expect(linesAt(c), ['지금 비 · 시간당 2mm', '11° · 미세먼지 좋음']);
  });

  test('비 + 꽃가루: 둘째 줄을 꽃가루가 차지', () {
    final c = day([hp(9), hp(10, precip: true, pop: 80, mm: 3), hp(11)], pollen: PollenLevel.high);
    final lines = widgetLines(c, 0, OutingScore.at(c, 0));
    expect(lines.map((l) => l.text), ['10시부터 비 · 3mm', '꽃가루 높음']);
    expect(lines[0].accent, '10시부터 비');
    expect(lines[1].tone, WidgetTone.warn);
  });

  test('비가 없으면 꽃가루·자외선이 한 줄을 같이 쓰고, 매우높음은 위험 색', () {
    final c = day([hp(13, uv: 9, temp: 19), hp(14)], pollen: PollenLevel.high);
    final lines = widgetLines(c, 0, OutingScore.at(c, 0));
    expect(lines.map((l) => l.text), ['꽃가루 높음 · 자외선 매우높음', '19° · 비 소식 없음']);
    expect(lines[0].tone, WidgetTone.danger);
  });

  test('1mm 미만, 강수량이 없으면 숫자 없이', () {
    expect(linesAt(day([hp(9), hp(10, precip: true, mm: 0.4)])).first, '10시부터 비 · 1mm 미만');
    expect(linesAt(day([hp(9), hp(10, pop: 70)])).first, '10시부터 비');
  });

  test('지금부터 오늘 끝까지 시간마다 계산한다(앱을 안 열어도 시간이 지나면 바뀜)', () {
    final c = day([hp(9), hp(10), hp(11, precip: true, mm: 2), hp(12)], now: 1);
    final snaps = widgetSnapshots(c);
    expect(snaps.map((s) => s.hour), [10, 11, 12]);
    expect(snaps.first.lines.first.text, '11시부터 비 · 2mm');
    expect(snaps[1].lines.first.text, '지금 비 · 시간당 2mm');
    final j = snaps.first.toJson();
    expect(j.keys, containsAll(['h', 's', 'g', 'gl', 'lines']));
  });
}
