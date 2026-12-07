import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'models.dart';
import 'places.dart';
import 'repository.dart';
import 'widget_summary.dart';

/// 홈 화면 위젯(종이·유리 두 종류)에 오늘 남은 시간의 내용을 넘긴다.
///
/// 저장 키 `nagado_widget` 에 JSON 하나:
/// `{place, date:'yyyy-MM-dd', current, sample, items:[WidgetSnapshot...]}`.
/// 위젯은 지금 시각에 맞는 칸을 골라 그린다. 날짜가 지났으면 '앱을 열어 주세요'.
/// 서버로 보내는 것은 없다. 기기 안(App Group / SharedPreferences)에만 둔다.
abstract final class HomeWidgetSync {
  static const appGroup = 'group.com.nagado.app';
  static const key = 'nagado_widget';
  static const androidProviders = ['PaperWidgetProvider', 'GlassWidgetProvider'];
  static const iOSKinds = ['NagadoPaperWidget', 'NagadoGlassWidget'];

  static bool get _supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (!_supported) return;
    try {
      await HomeWidget.setAppGroupId(appGroup);
    } catch (e) {
      debugPrint('home widget init failed: $e');
    }
  }

  @visibleForTesting
  static Map<String, Object?> payload(Place place, DayConditions c, Sensitivity s, {DateTime? now}) {
    // 날짜는 기기 기준 오늘. 서버의 fetchedAt 은 마지막 수집 시각이라 며칠 전일 수 있다(시간별 값은 이미 오늘 것).
    final d = now ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return {
      'place': displayName(place),
      'current': place.isCurrent,
      'sample': c.isSample,
      'date': '${d.year}-${two(d.month)}-${two(d.day)}',
      'items': [for (final w in widgetSnapshots(c, s)) w.toJson()],
    };
  }

  /// 실패해도 앱 동작에는 영향이 없게 조용히 넘어간다.
  static Future<void> push(Place place, DayConditions c, Sensitivity s) async {
    if (!_supported) return;
    try {
      final data = payload(place, c, s);
      await HomeWidget.saveWidgetData<String>(key, jsonEncode(data));
      for (var i = 0; i < androidProviders.length; i++) {
        await HomeWidget.updateWidget(androidName: androidProviders[i], iOSName: iOSKinds[i]);
      }
      // 안드로이드: 매시 정각마다 다시 그리게 예약한다(정확하지 않아도 됨). 자정에도 한 번 — 날짜가 지나면 '앱을 열어 주세요'.
      // iOS 는 위젯이 스스로 시간별 타임라인을 만든다.
      if (defaultTargetPlatform == TargetPlatform.android) {
        final d = DateTime.now();
        final times = [
          for (final w in (data['items'] as List).cast<Map<String, Object?>>().skip(1)) DateTime(d.year, d.month, d.day, w['h'] as int),
          DateTime(d.year, d.month, d.day + 1),
        ];
        for (final p in androidProviders) {
          await HomeWidget.scheduleWidgetUpdates(times, androidName: p);
        }
      }
    } catch (e) {
      debugPrint('home widget update failed: $e');
    }
  }
}
