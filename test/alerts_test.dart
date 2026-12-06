import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/alerts.dart';
import 'package:nagado/data/models.dart';

void main() {
  DayConditions day(Map<int, (int pop, bool precip)> rain, {int now = 2}) => DayConditions(
        placeName: '교2동',
        hours: [
          for (var h = 6; h < 24; h++)
            HourPoint(
              hour: h, temp: 10, pop: rain[h]?.$1 ?? 0, precip: rain[h]?.$2 ?? false,
              wind: 1, humidity: 50, pm10: null, pm25: null, uv: 0,
            ),
        ],
        nowIndex: now, // 8시
        sunsetMinutes: 17 * 60,
        pollen: PollenLevel.low,
        fetchedAt: DateTime(2026, 12, 4, 8),
      );
  final now = DateTime(2026, 12, 4, 8, 10);

  test('3시간 안 첫 비 소식 시각', () {
    expect(upcomingRain(day({10: (70, false)}), now), DateTime(2026, 12, 4, 10));
    expect(upcomingRain(day({11: (0, true), 10: (40, false)}), now), DateTime(2026, 12, 4, 11), reason: '강수확률 60% 미만은 무시');
  });

  test('3시간 넘으면·지금 오는 중이면 없음', () {
    expect(upcomingRain(day({12: (90, true)}), now), isNull);
    expect(upcomingRain(day({8: (90, true), 9: (90, true)}), now), isNull);
  });
}
