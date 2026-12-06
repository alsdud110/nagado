import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nagado/data/places.dart';
import 'package:nagado/data/repository.dart';

void main() {
  // 천호1동(강동구) 중심점. 동 코드 앞 5자리 11740 = 강동구.
  const cheonho = Place('천호1동', 37.5450, 127.1420, isCurrent: true, code: '1174052000', area: '서울특별시 강동구');

  Map<String, dynamic> ready(String region) => {
        'region': region,
        'pending': false,
        'hours': [
          for (var h = 0; h < 24; h++) {'hour': h, 'temp': 10, 'pop': 0, 'pty': 0, 'wind': 1, 'humidity': 50, 'uv': null},
        ],
        'air': null,
        'sun': null,
        'pollen': null,
      };

  SupabaseRepository repo(Future<http.Response> Function(http.Request) handler) => SupabaseRepository(
        baseUrl: 'https://example.supabase.co',
        anonKey: 'test',
        client: MockClient(handler),
        pendingDelay: Duration.zero,
        pendingTries: 3,
      );

  http.Response json(Object? body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

  test('서버에는 격자와 시군구 코드만 보낸다', () {
    final s = spotFor(cheonho)!;
    expect(s.areaNo, '1174000000');
    expect(s.toJson().keys, unorderedEquals(['p_nx', 'p_ny', 'p_area']));
    expect(jsonEncode(s.toJson()), isNot(contains('천호')));
    expect(spotFor(presetPlaces['서울']!.first), isNull, reason: '프리셋 동네는 기존 방식');
    final picked = Place('천호1동', cheonho.lat, cheonho.lon, code: cheonho.code, area: cheonho.area);
    expect(spotFor(picked)?.areaNo, '1174000000', reason: '직접 고른 동도 동 단위로');
    expect(regionNameFor(picked), '강동구', reason: '서버 함수가 없으면 가까운 프리셋으로');
  });

  test('처음엔 pending → 다시 물어서 받는다', () async {
    var calls = 0;
    final c = await repo((req) async {
      expect(req.url.path, endsWith('/rpc/spot_conditions'));
      calls++;
      return json(calls < 2 ? {'pending': true, 'hours': []} : ready('강동구'));
    }).load(cheonho);
    expect(calls, 2);
    expect(c.placeName, '천호1동');
  });

  test('서버에 spot_conditions 가 아직 없으면(배포 전) 가까운 프리셋 동네로', () async {
    final paths = <String>[];
    final c = await repo((req) async {
      paths.add(req.url.path.split('/').last);
      if (req.url.path.endsWith('spot_conditions')) return json({'code': 'PGRST202'}, 404);
      expect(jsonDecode(req.body), {'p_region': '강동구'});
      return json(ready('강동구'));
    }).load(cheonho);
    expect(paths, ['spot_conditions', 'today_conditions']);
    expect(c.placeName, '천호1동');
  });

  test('계속 pending 이면 오류(화면에는 일반 문구)', () async {
    await expectLater(
      repo((_) async => json({'pending': true, 'hours': []})).load(cheonho),
      throwsA(isA<RepositoryException>()),
    );
  });
}
