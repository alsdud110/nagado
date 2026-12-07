import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart' show MobileAds;

import 'app.dart';
import 'data/ads.dart';
import 'data/alerts.dart';
import 'data/app_state.dart';
import 'data/home_widget_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await AppState.load();
  await Alerts.init();
  await HomeWidgetSync.init();
  // 시각을 바꾼 뒤나 재설치 뒤에도 맞게, 켜져 있으면 열 때마다 다시 예약한다.
  if (state.morningAlert) await Alerts.morning(state.morningAlertMinutes);
  // 광고는 기다리지 않는다. 실패해도 배너 자리만 비고 앱은 그대로 돈다.
  if (AdConfig.bannerUnitId != null) unawaited(_startAds());
  runApp(NagadoApp(state: state));
}

Future<void> _startAds() async {
  try {
    await MobileAds.instance.initialize();
  } catch (e) {
    debugPrint('ads init failed: $e');
  }
}
