import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/models.dart';
import 'package:nagado/data/places.dart';
import 'package:nagado/data/repository.dart';

void main() {
  Map<String, dynamic> hour(int h, {double? temp = 10, int? pty = 0, int? uv}) =>
      {'hour': h, 'temp': temp, 'pop': 20, 'pty': pty, 'wind': 2.1, 'humidity': 50, 'uv': uv};

  test('today_conditions 응답을 하루치 조건으로 바꾼다', () {
    final c = parseConditions({
      'region': '강동구',
      'hours': [for (var h = 0; h < 24; h++) hour(h, pty: h == 15 ? 1 : 0, uv: h == 12 ? 6 : null)],
      'air': {'pm10': 41, 'pm25': 23, 'time': '2026-12-04 14:00'},
      'sun': {'sunrise': '0738', 'sunset': '171402'},
      'pollen': {'pine': null, 'oak': 2, 'weeds': null},
      'updated_at': '2026-12-04T05:45:00+00:00',
    }, placeName: '강동구', now: DateTime(2026, 12, 4, 14, 50));

    expect(c.hours.first.hour, 6, reason: '6시 이전은 잘라낸다');
    expect(c.now.hour, 14);
    expect(c.hours.firstWhere((h) => h.hour == 15).precip, isTrue);
    expect(c.hours.firstWhere((h) => h.hour == 12).uv, 6);
    expect(c.now.uv, 0, reason: '자외선 값이 없으면 0');
    expect(c.now.pm10, 41);
    expect(c.sunsetMinutes, 17 * 60 + 14);
    expect(c.pollen, PollenLevel.high);
    expect(c.isSample, isFalse);
  });

  test('새벽에는 지금 시각부터 보여 주고, 빈 값은 감점 없는 쪽으로', () {
    final c = parseConditions({
      'hours': [hour(2, temp: null), hour(3), hour(4)],
      'air': null,
      'sun': null,
      'pollen': null,
    }, placeName: 'x', now: DateTime(2026, 12, 4, 3, 10));
    expect(c.hours.map((h) => h.hour), [3, 4], reason: '기온 없는 칸은 건너뛴다');
    expect(c.now.hour, 3);
    expect(c.now.pm25, isNull, reason: '미세먼지는 0 이 아니라 측정 없음');
    expect(c.sunsetMinutes, 18 * 60);
    expect(c.pollen, PollenLevel.low);
  });

  test('데이터가 아직 없으면 오류', () {
    expect(() => parseConditions({'hours': []}, placeName: 'x', now: DateTime(2026, 12, 4, 12)),
        throwsA(isA<RepositoryException>()));
  });

  test('현재 위치는 기기 안에서 가장 가까운 동네로 바꾼다', () {
    expect(regionNameFor(const Place('현재 위치', 37.53, 127.13, isCurrent: true)), '강동구');
    expect(regionNameFor(const Place('현재 위치', 35.16, 129.06, isCurrent: true)), '부산');
    expect(regionNameFor(const Place('마포구', 0, 0)), '마포구');
  });
}
