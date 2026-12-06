import 'dart:io';

import 'package:flutter/foundation.dart';

/// AdMob 광고 정보. 공개돼도 되는 값이다.
///
/// 넣을 곳이 두 군데다.
/// - **광고 단위 ID** (가운데가 `/`): 아래 [bannerAndroid]·[bannerIos]
/// - **앱 ID** (가운데가 `~`): android/app/src/main/AndroidManifest.xml 의 APPLICATION_ID,
///   ios/Runner/Info.plist 의 GADApplicationIdentifier.
abstract final class AdConfig {
  /// AdMob 에서 만든 '배너' 광고 단위 ID. 비워 두면 출시 빌드에서는 광고 자리가 아예 안 보인다.
  static const bannerAndroid = 'ca-app-pub-7446781962805745/3247998219';
  static const bannerIos = 'ca-app-pub-7446781962805745/7185254121';

  // Google 이 공개한 테스트용 배너 단위. 디버그 빌드는 늘 이것을 쓴다
  // (개발 중에 진짜 광고를 누르면 계정이 정지될 수 있다).
  static const _testAndroid = 'ca-app-pub-3940256099942544/6300978111';
  static const _testIos = 'ca-app-pub-3940256099942544/2934735716';

  /// 지금 빌드·기기에서 쓸 배너 단위. 광고를 쓸 수 없으면 null.
  static String? get bannerUnitId {
    // 위젯 테스트에는 광고 SDK가 없다.
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) return null;
    // 스토어 스크린샷 촬영용(--dart-define=NO_ADS=true): 테스트 광고가 찍히지 않게.
    if (const bool.fromEnvironment('NO_ADS')) return null;
    final (real, test) = switch (defaultTargetPlatform) {
      TargetPlatform.android => (bannerAndroid, _testAndroid),
      TargetPlatform.iOS => (bannerIos, _testIos),
      _ => ('', ''),
    };
    final id = kDebugMode ? test : real;
    return id.isEmpty ? null : id;
  }
}
