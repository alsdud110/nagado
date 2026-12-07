import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'models.dart';
import 'places.dart';
import 'sample_data.dart';

/// 날씨·대기 조건을 가져오는 곳.
///
/// 실제 운영에서는 Supabase가 공공데이터 API를 정해진 시간마다 받아 저장해 두고,
/// 앱은 Supabase 테이블만 읽는다(공공데이터 인증키는 앱에 넣지 않는다).
abstract interface class ConditionsRepository {
  Future<DayConditions> load(Place place);
}

/// 예시 데이터. API 연동 전 화면 확인용.
class SampleRepository implements ConditionsRepository {
  SampleRepository(this.scenario);

  SampleScenario scenario;

  @override
  Future<DayConditions> load(Place place) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    return sampleConditions(scenario, displayName(place));
  }
}

/// 서버에서 데이터를 못 받았을 때. 메시지는 로그용이고 화면에는 일반 문구만 보여 준다.
class RepositoryException implements Exception {
  const RepositoryException(this.message);
  final String message;
  @override
  String toString() => 'RepositoryException: $message';
}

/// Supabase 에 모아 둔 공공데이터를 읽는다. 앱은 `today_conditions` 함수 하나만 호출한다.
///
/// 주소와 공개(anon/publishable) 키는 코드에 넣지 않고 빌드할 때 주입한다:
/// `flutter run --dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...`
/// 둘 중 하나라도 없으면 [fromEnvironment]가 null 을 돌려주고 앱은 예시 데이터로 동작한다.
class SupabaseRepository implements ConditionsRepository {
  SupabaseRepository({
    required this.baseUrl,
    required this.anonKey,
    http.Client? client,
    this.pendingDelay = const Duration(seconds: 3),
    this.pendingTries = 8,
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final String anonKey;
  final http.Client _client;

  /// 현재 위치를 처음 물으면 서버가 그때 받아 오느라 pending 을 준다. 이 간격으로 이만큼 다시 묻는다.
  final Duration pendingDelay;
  final int pendingTries;

  static SupabaseRepository? fromEnvironment() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_ANON_KEY');
    if (url.isEmpty || key.isEmpty || !url.startsWith('https://')) return null;
    return SupabaseRepository(baseUrl: url.endsWith('/') ? url.substring(0, url.length - 1) : url, anonKey: key);
  }

  @override
  Future<DayConditions> load(Place place) async {
    final spot = spotFor(place);
    if (spot != null) {
      final body = await _loadSpot(spot);
      if (body != null) return parseConditions(body, placeName: displayName(place), now: DateTime.now());
    }
    final region = regionNameFor(place);
    final (status, body) = await _rpc('today_conditions', {'p_region': region});
    if (status != 200) throw RepositoryException('today_conditions HTTP $status');
    if (body is! Map<String, dynamic>) throw RepositoryException('no data for $region');
    return parseConditions(body, placeName: displayName(place), now: DateTime.now());
  }

  /// 현재 위치(격자·시군구). 서버에 아직 함수가 없거나(배포 전) 범위 밖이면 null → 가까운 프리셋 동네로.
  Future<Map<String, dynamic>?> _loadSpot(Spot spot) async {
    for (var i = 0; i < pendingTries; i++) {
      final (status, body) = await _rpc('spot_conditions', spot.toJson());
      if (status == 404) return null; // spot_conditions 배포 전
      if (status != 200) throw RepositoryException('spot_conditions HTTP $status');
      if (body is! Map<String, dynamic>) return null; // 서버가 이 격자·시군구를 받지 않음
      if (body['pending'] != true) return body;
      await Future<void>.delayed(pendingDelay);
    }
    throw const RepositoryException('spot_conditions still pending');
  }

  Future<(int, Object?)> _rpc(String fn, Map<String, Object> args) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/rest/v1/rpc/$fn'),
          headers: {'apikey': anonKey, 'Content-Type': 'application/json'},
          body: jsonEncode(args),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return (res.statusCode, null);
    return (200, jsonDecode(utf8.decode(res.bodyBytes)));
  }
}

/// 서버에 보내는 현재 위치: 기상청 5km 격자 + 시군구 코드. 동 이름·좌표는 보내지 않는다.
class Spot {
  const Spot(this.nx, this.ny, this.areaNo);
  final int nx;
  final int ny;

  /// 시군구 행정코드 10자리(행정동 코드 앞 5자리 + 00000).
  final String areaNo;

  Map<String, Object> toJson() => {'p_nx': nx, 'p_ny': ny, 'p_area': areaNo};
}

/// 동 코드가 있는 장소(현재 위치·직접 고른 동)만 [Spot]으로. 프리셋 동네·예전 형식의 현재 위치는 null.
Spot? spotFor(Place place) {
  final code = place.code;
  if (code == null || !RegExp(r'^\d{10}$').hasMatch(code)) return null;
  final (nx, ny) = place.grid;
  return Spot(nx, ny, '${code.substring(0, 5)}00000');
}

/// 화면에 보일 이름. 현재 위치는 행정동 이름(예: 천호2동).
/// 동을 찾기 전 버전에서 저장된 현재 위치('현재 위치', 코드 없음)는 가까운 동네 이름으로 보여 준다.
String displayName(Place place) => place.isCurrent && place.code == null ? regionNameFor(place) : place.name;

/// 장소 → 서버의 동네 이름. 현재 위치·고른 동은 기기 안에서 가장 가까운 동네로 바꾼다(위치는 서버로 보내지 않는다).
String regionNameFor(Place place) {
  if (!place.isCurrent && place.code == null) return place.name;
  Place? best;
  var bestD = double.infinity;
  for (final group in presetPlaces.values) {
    for (final p in group) {
      final dLat = p.lat - place.lat;
      final dLon = (p.lon - place.lon) * math.cos(place.lat * math.pi / 180);
      final d = dLat * dLat + dLon * dLon;
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
  }
  return best!.name;
}

/// `today_conditions` 응답 → [DayConditions]. 비어 있는 값은 감점이 없는 쪽(0·낮음)으로 둔다.
/// 미세먼지만은 null 로 남겨 화면에 '측정 없음'으로 보여 준다(점수에서는 감점 없음).
DayConditions parseConditions(Map<String, dynamic> j, {required String placeName, required DateTime now}) {
  double? d(Object? v) => v is num ? v.toDouble() : null;
  final air = j['air'] as Map<String, dynamic>?;
  final pm10 = d(air?['pm10'])?.round();
  final pm25 = d(air?['pm25'])?.round();

  final firstHour = math.min(6, now.hour);
  final hours = <HourPoint>[
    for (final h in (j['hours'] as List? ?? const []).cast<Map<String, dynamic>>())
      if (d(h['temp']) != null && (h['hour'] as num) >= firstHour)
        HourPoint(
          hour: (h['hour'] as num).toInt(),
          temp: d(h['temp'])!,
          pop: d(h['pop'])?.round() ?? 0,
          precip: (d(h['pty']) ?? 0) > 0,
          wind: d(h['wind']) ?? 0,
          humidity: d(h['humidity'])?.round() ?? 0,
          pm10: pm10,
          pm25: pm25,
          uv: d(h['uv'])?.round() ?? 0,
          rainMm: d(h['pcp']),
        ),
  ];
  if (hours.isEmpty) throw const RepositoryException('no hourly rows yet');

  var nowIndex = 0;
  for (var i = 0; i < hours.length; i++) {
    if (hours[i].hour <= now.hour) nowIndex = i;
  }

  final sunsetRaw = ((j['sun'] as Map<String, dynamic>?)?['sunset'] as String?)?.trim() ?? '';
  final sunsetMinutes = sunsetRaw.length >= 4
      ? (int.tryParse(sunsetRaw.substring(0, 2)) ?? 18) * 60 + (int.tryParse(sunsetRaw.substring(2, 4)) ?? 0)
      : 18 * 60;

  final pollenMap = j['pollen'] as Map<String, dynamic>?;
  final pollenValues = [for (final k in const ['pine', 'oak', 'weeds']) d(pollenMap?[k])?.round()].whereType<int>();
  final pollen = pollenValues.isEmpty
      ? PollenLevel.low
      : PollenLevel.values[pollenValues.reduce(math.max).clamp(0, PollenLevel.values.length - 1)];

  return DayConditions(
    placeName: placeName,
    hours: hours,
    nowIndex: nowIndex,
    sunsetMinutes: sunsetMinutes,
    pollen: pollen,
    fetchedAt: DateTime.tryParse(j['updated_at'] as String? ?? '')?.toLocal() ?? now,
  );
}
