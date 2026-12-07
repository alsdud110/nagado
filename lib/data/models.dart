/// 날씨·대기 데이터 모델.
///
/// 공공데이터 API 응답(기상청 단기예보, 에어코리아, 생활기상지수, 꽃가루, 출몰시각)을
/// 앱이 쓰기 좋은 형태로 정리한 값이다. 실제 API 연동 전에는 [SampleConditions]가 채운다.
library;

/// 한 시간 단위 예보·측정값.
class HourPoint {
  const HourPoint({
    required this.hour,
    required this.temp,
    required this.pop,
    required this.precip,
    required this.wind,
    required this.humidity,
    required this.pm10,
    required this.pm25,
    required this.uv,
    this.rainMm,
  });

  /// 0~23시.
  final int hour;

  /// 기온(℃) — 단기예보 TMP.
  final double temp;

  /// 강수확률(%) — 단기예보 POP.
  final int pop;

  /// 비·눈이 오는 중인지 — 단기예보 PTY != 0.
  final bool precip;

  /// 풍속(m/s) — 단기예보 WSD.
  final double wind;

  /// 습도(%) — 단기예보 REH.
  final int humidity;

  /// 미세먼지(㎍/㎥) — 에어코리아 pm10Value. 측정소 점검 등으로 값이 없으면 null.
  final int? pm10;

  /// 초미세먼지(㎍/㎥) — 에어코리아 pm25Value. 값이 없으면 null.
  final int? pm25;

  /// 자외선지수 — 생활기상지수.
  final int uv;

  /// 1시간 강수량(mm) — 단기예보 PCP. 비가 없거나 값이 없으면 null(위젯 표시용).
  final double? rainMm;
}

enum PollenLevel {
  low('낮음'),
  normal('보통'),
  high('높음'),
  veryHigh('매우높음');

  const PollenLevel(this.label);
  final String label;
}

/// 하루치 조건(오늘 시간대별 + 일몰 + 꽃가루).
class DayConditions {
  const DayConditions({
    required this.placeName,
    required this.hours,
    required this.nowIndex,
    required this.sunsetMinutes,
    required this.pollen,
    required this.fetchedAt,
    this.isSample = false,
  });

  final String placeName;
  final List<HourPoint> hours;

  /// [hours]에서 '지금'에 해당하는 인덱스.
  final int nowIndex;

  /// 일몰 시각(자정부터 분).
  final int sunsetMinutes;
  final PollenLevel pollen;
  final DateTime fetchedAt;

  /// 실제 API가 아니라 예시 데이터인지.
  final bool isSample;

  HourPoint get now => hours[nowIndex];
}

/// 사용자가 더 민감하게 반응하는 항목. 켜면 해당 감점이 1.4배.
class Sensitivity {
  const Sensitivity({this.dust = false, this.heat = false, this.cold = false, this.pollen = false});

  final bool dust;
  final bool heat;
  final bool cold;
  final bool pollen;

  Sensitivity copyWith({bool? dust, bool? heat, bool? cold, bool? pollen}) => Sensitivity(
        dust: dust ?? this.dust,
        heat: heat ?? this.heat,
        cold: cold ?? this.cold,
        pollen: pollen ?? this.pollen,
      );

  Map<String, bool> toJson() => {'dust': dust, 'heat': heat, 'cold': cold, 'pollen': pollen};

  factory Sensitivity.fromJson(Map<String, dynamic> j) => Sensitivity(
        dust: j['dust'] == true,
        heat: j['heat'] == true,
        cold: j['cold'] == true,
        pollen: j['pollen'] == true,
      );
}
