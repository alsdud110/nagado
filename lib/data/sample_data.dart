import 'models.dart';

/// 실제 API 연동 전 화면 확인용 예시 날씨.
enum SampleScenario {
  spring('맑은 봄날'),
  dust('미세먼지 나쁨'),
  rain('오후에 비'),
  heat('한여름 폭염'),
  cold('한겨울 칼바람');

  const SampleScenario(this.label);
  final String label;
}

const _hours = [7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22];

List<int> _same(int v) => List.filled(_hours.length, v);

DayConditions sampleConditions(SampleScenario s, String placeName) {
  final d = switch (s) {
    SampleScenario.spring => (
        now: 13, sunset: 19 * 60 + 12, pollen: PollenLevel.high,
        t: [11, 13, 15, 17, 19, 20, 21, 22, 22, 21, 20, 18, 16, 15, 14, 13],
        pop: [0, 0, 0, 0, 0, 0, 10, 10, 10, 0, 0, 0, 0, 0, 0, 0], pty: _same(0),
        wsd: [2, 2, 2, 3, 3, 3, 4, 4, 3, 3, 2, 2, 2, 1, 1, 1], reh: _same(45),
        pm10: [35, 38, 40, 42, 40, 38, 35, 33, 32, 33, 36, 40, 42, 44, 45, 45],
        pm25: [14, 15, 16, 17, 16, 15, 14, 13, 13, 14, 15, 17, 18, 19, 19, 19],
        uv: [1, 2, 3, 4, 5, 6, 6, 6, 5, 4, 3, 1, 0, 0, 0, 0],
      ),
    SampleScenario.dust => (
        now: 10, sunset: 17 * 60 + 35, pollen: PollenLevel.low,
        t: [3, 4, 5, 7, 8, 9, 10, 10, 10, 9, 8, 7, 6, 5, 5, 4], pop: _same(0), pty: _same(0),
        wsd: _same(1), reh: _same(55),
        pm10: [110, 120, 125, 130, 128, 120, 110, 100, 95, 92, 95, 105, 115, 120, 125, 125],
        pm25: [70, 76, 80, 84, 82, 78, 70, 62, 56, 52, 55, 62, 70, 76, 80, 80],
        uv: [0, 1, 1, 2, 2, 3, 3, 2, 2, 1, 0, 0, 0, 0, 0, 0],
      ),
    SampleScenario.rain => (
        now: 10, sunset: 18 * 60 + 48, pollen: PollenLevel.low,
        t: [16, 17, 18, 19, 20, 20, 19, 18, 17, 17, 16, 16, 15, 15, 14, 14],
        pop: [10, 10, 20, 30, 40, 60, 80, 90, 90, 80, 60, 40, 30, 20, 10, 10],
        pty: [0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0],
        wsd: [2, 3, 3, 4, 5, 6, 7, 7, 6, 5, 4, 3, 3, 2, 2, 2],
        reh: [60, 62, 65, 70, 75, 85, 95, 95, 95, 92, 88, 85, 80, 75, 72, 70],
        pm10: _same(25), pm25: _same(10), uv: [1, 1, 2, 2, 2, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0],
      ),
    SampleScenario.heat => (
        now: 14, sunset: 19 * 60 + 50, pollen: PollenLevel.low,
        t: [27, 28, 30, 31, 33, 34, 35, 35, 35, 34, 33, 31, 30, 29, 28, 28],
        pop: [0, 0, 0, 0, 0, 0, 10, 20, 20, 10, 0, 0, 0, 0, 0, 0], pty: _same(0), wsd: _same(2),
        reh: [80, 78, 72, 68, 62, 58, 55, 55, 56, 60, 65, 70, 75, 80, 82, 85],
        pm10: _same(30), pm25: _same(14), uv: [1, 2, 4, 6, 8, 9, 10, 10, 9, 7, 5, 3, 1, 0, 0, 0],
      ),
    SampleScenario.cold => (
        now: 12, sunset: 17 * 60 + 20, pollen: PollenLevel.low,
        t: [-10, -9, -8, -7, -5, -4, -3, -3, -3, -4, -5, -6, -7, -8, -8, -9], pop: _same(0), pty: _same(0),
        wsd: [8, 8, 9, 10, 11, 11, 10, 10, 9, 9, 8, 8, 8, 7, 7, 7], reh: _same(35),
        pm10: _same(28), pm25: _same(12), uv: [0, 0, 1, 1, 2, 2, 2, 2, 1, 1, 0, 0, 0, 0, 0, 0],
      ),
  };
  return DayConditions(
    placeName: placeName,
    hours: [
      for (var i = 0; i < _hours.length; i++)
        HourPoint(
          hour: _hours[i],
          temp: d.t[i].toDouble(),
          pop: d.pop[i],
          precip: d.pty[i] != 0,
          wind: d.wsd[i].toDouble(),
          humidity: d.reh[i],
          pm10: d.pm10[i],
          pm25: d.pm25[i],
          uv: d.uv[i],
        ),
    ],
    nowIndex: _hours.indexOf(d.now),
    sunsetMinutes: d.sunset,
    pollen: d.pollen,
    fetchedAt: DateTime.now(),
    isSample: true,
  );
}
