import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'dong.dart';
import 'places.dart';

sealed class LocationResult {
  const LocationResult();
}

class LocationOk extends LocationResult {
  const LocationOk(this.place);
  final Place place;
}

class LocationFail extends LocationResult {
  const LocationFail(this.message, {this.retryable = false});
  final String message;

  /// 위치를 제때 못 잡았을 뿐(권한·위치 서비스·국외 문제가 아님) — 잠시 뒤 다시 찾으면 될 수 있다.
  /// 권한 실패는 다시 찾으면 권한 팝업이 또 뜨므로 false.
  final bool retryable;
}

/// 현재 위치를 한 번 잡아 행정동으로 바꾼다. 동을 가리려면 100m 안팎 정확도가 필요해서
/// 중간 정확도(와이파이·기지국 수준)로 요청한다.
/// 사용자가 앱 안에서 위치정보 수집에 동의한 뒤에만 부른다([AppState.locationConsent]).
/// 실제 좌표는 기기 안에서 동을 찾는 데만 쓰고 버린다. 저장하는 것은 동 코드·이름·동 중심점뿐이다.
Future<LocationResult> currentPlace() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationFail('위치 서비스가 꺼져 있어요');
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return const LocationFail('위치 권한이 없어서 직접 동네를 골라 주세요');
    }
    final (pos, index) = await (_position(), DongIndex.load()).wait;
    if (pos == null) return const LocationFail('위치를 찾지 못했어요. 직접 골라 주세요', retryable: true);
    final dong = index.find(pos.latitude, pos.longitude);
    if (dong == null) return const LocationFail('국내에서만 현재 위치를 쓸 수 있어요');
    return LocationOk(Place(dong.name, dong.lat, dong.lon, isCurrent: true, code: dong.code, area: '${dong.sido} ${dong.sgg}'));
  } catch (e) {
    debugPrint('location failed: $e');
    return const LocationFail('위치를 찾지 못했어요. 직접 골라 주세요', retryable: true);
  }
}

/// 지금 위치. 1분 안의 마지막 위치가 있으면 바로 그것을 쓴다(앱을 열 때 기다리지 않게, 이동 중이면 금방 낡으므로 짧게).
/// 없으면 새로 잡고, 제한 시간 안에 못 잡으면 30분 안의 마지막 위치, 그것도 없으면 null.
Future<Position?> _position() async {
  // 안드로이드: Google 위치 서비스 대신 기기 LocationManager 를 쓴다. Google 경로는 '위치 정확도'가
  // 꺼져 있으면 켜 달라는 시스템 팝업을 띄우고, 팝업이 떠 있는 동안 제한 시간이 흘러 실패한다.
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  Future<Position?> lastWithin(Duration age) async {
    if (kIsWeb) return null;
    final last = await Geolocator.getLastKnownPosition(forceAndroidLocationManager: android);
    if (last == null || DateTime.now().difference(last.timestamp) > age) return null;
    return last;
  }

  final recent = await lastWithin(const Duration(minutes: 1));
  if (recent != null) return recent;
  final settings = android
      ? AndroidSettings(accuracy: LocationAccuracy.medium, timeLimit: const Duration(seconds: 15), forceLocationManager: true)
      : const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15));
  try {
    return await Geolocator.getCurrentPosition(locationSettings: settings);
  } catch (e) {
    debugPrint('current position failed, trying last known: $e');
    return lastWithin(const Duration(minutes: 30));
  }
}
