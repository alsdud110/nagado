import 'dart:math' as math;

/// 날씨를 볼 장소.
class Place {
  const Place(this.name, this.lat, this.lon, {this.isCurrent = false, this.code, this.area});

  /// 현재 위치면 행정동 이름(예: 천호2동).
  final String name;

  /// 현재 위치면 실제 위치가 아니라 그 행정동의 중심점.
  final double lat;
  final double lon;

  /// GPS로 잡은 '현재 위치'인지.
  final bool isCurrent;

  /// 행정동 코드 10자리(현재 위치·직접 고른 동).
  final String? code;

  /// 그 동의 시도·시군구(예: 서울특별시 강동구).
  final String? area;

  /// 기상청 단기예보 격자 좌표.
  (int nx, int ny) get grid => kmaGrid(lat, lon);

  Map<String, Object> toJson() => {
        'name': name,
        'lat': lat,
        'lon': lon,
        'cur': isCurrent,
        'code': ?code,
        'area': ?area,
      };

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        j['name'] as String,
        (j['lat'] as num).toDouble(),
        (j['lon'] as num).toDouble(),
        isCurrent: j['cur'] == true,
        code: j['code'] as String?,
        area: j['area'] as String?,
      );

  @override
  // 동 이름은 전국에 겹친다(중앙동 등) → 코드까지 본다.
  bool operator ==(Object other) => other is Place && other.name == name && other.isCurrent == isCurrent && other.code == code;

  @override
  int get hashCode => Object.hash(name, isCurrent, code);
}

/// 고를 수 있는 지역(구청·시청 근처 좌표, 5km 격자 계산용이라 대략값이면 충분).
const presetPlaces = <String, List<Place>>{
  '서울': [
    Place('강남구', 37.5172, 127.0473), Place('강동구', 37.5301, 127.1238), Place('강북구', 37.6396, 127.0257),
    Place('강서구', 37.5509, 126.8495), Place('관악구', 37.4784, 126.9516), Place('광진구', 37.5385, 127.0823),
    Place('구로구', 37.4955, 126.8875), Place('금천구', 37.4569, 126.8955), Place('노원구', 37.6542, 127.0568),
    Place('도봉구', 37.6688, 127.0471), Place('동대문구', 37.5744, 127.0396), Place('동작구', 37.5124, 126.9393),
    Place('마포구', 37.5663, 126.9019), Place('서대문구', 37.5791, 126.9368), Place('서초구', 37.4837, 127.0324),
    Place('성동구', 37.5634, 127.0369), Place('성북구', 37.5894, 127.0167), Place('송파구', 37.5145, 127.1059),
    Place('양천구', 37.5170, 126.8665), Place('영등포구', 37.5264, 126.8962), Place('용산구', 37.5326, 126.9905),
    Place('은평구', 37.6027, 126.9291), Place('종로구', 37.5735, 126.9790), Place('중구', 37.5641, 126.9979),
    Place('중랑구', 37.6066, 127.0927),
  ],
  '경기·인천': [
    Place('수원', 37.2636, 127.0286), Place('성남', 37.4200, 127.1267), Place('고양', 37.6584, 126.8320),
    Place('용인', 37.2411, 127.1776), Place('부천', 37.5034, 126.7660), Place('하남', 37.5393, 127.2149),
    Place('인천', 37.4563, 126.7052),
  ],
  '광역시·제주': [
    Place('부산', 35.1796, 129.0756), Place('대구', 35.8714, 128.6014), Place('광주', 35.1595, 126.8526),
    Place('대전', 36.3504, 127.3845), Place('울산', 35.5384, 129.3114), Place('세종', 36.4800, 127.2890),
    Place('제주', 33.4996, 126.5312),
  ],
};

/// 위경도 → 기상청 단기예보 격자(nx, ny). 기상청 공개 LCC 변환식.
(int, int) kmaGrid(double lat, double lon) {
  const re = 6371.00877 / 5.0; // 지구 반경 / 격자 간격(km)
  const deg = math.pi / 180.0;
  const slat1 = 30.0 * deg, slat2 = 60.0 * deg, olon = 126.0 * deg, olat = 38.0 * deg;
  const xo = 43.0, yo = 136.0;
  var sn = math.tan(math.pi * 0.25 + slat2 * 0.5) / math.tan(math.pi * 0.25 + slat1 * 0.5);
  sn = math.log(math.cos(slat1) / math.cos(slat2)) / math.log(sn);
  var sf = math.tan(math.pi * 0.25 + slat1 * 0.5);
  sf = math.pow(sf, sn) * math.cos(slat1) / sn;
  var ro = math.tan(math.pi * 0.25 + olat * 0.5);
  ro = re * sf / math.pow(ro, sn);
  var ra = math.tan(math.pi * 0.25 + lat * deg * 0.5);
  ra = re * sf / math.pow(ra, sn);
  var theta = lon * deg - olon;
  if (theta > math.pi) theta -= 2.0 * math.pi;
  if (theta < -math.pi) theta += 2.0 * math.pi;
  theta *= sn;
  final x = (ra * math.sin(theta) + xo + 0.5).floor();
  final y = (ro - ra * math.cos(theta) + yo + 0.5).floor();
  return (x, y);
}
