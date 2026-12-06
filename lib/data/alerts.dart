import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';

/// 3시간 안 첫 비 소식(비·눈 예보 또는 강수확률 60% 이상)의 시각. 지금 이미 오고 있거나 없으면 null.
DateTime? upcomingRain(DayConditions c, DateTime now) {
  if (c.now.precip) return null;
  for (var j = c.nowIndex + 1; j < c.hours.length && j <= c.nowIndex + 3; j++) {
    final h = c.hours[j];
    if (h.precip || h.pop >= 60) return DateTime(now.year, now.month, now.day, h.hour);
  }
  return null;
}

/// 기기 안 예약 알림(서버 푸시 없음). 아침 알림은 정한 시각에 매일, 비 알림은 날씨를 받을 때 예약한다.
/// 알림이 실패해도 앱은 계속 돌아야 하므로 여기서 오류를 삼키고 로그만 남긴다.
abstract final class Alerts {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _morningId = 1;
  static const _rainId = 2;
  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('outing', '외출 알림', channelDescription: '아침 점수 알림과 비 소식'),
    iOS: DarwinNotificationDetails(),
  );

  static Future<void> init() => _safe(() async {
        tzdata.initializeTimeZones();
        // shortcut: 국내 전용 앱이라 기기 시간대를 읽지 않고 서울로 고정한다. 해외를 지원하면 기기 시간대를 읽어야 한다.
        tz.setLocalLocation(tz.getLocation('Asia/Seoul'));
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher'),
            // 권한은 사용자가 알림을 켤 때 묻는다.
            iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
          ),
        );
      });

  /// 알림 권한을 묻는다(이미 허용했으면 바로 true).
  static Future<bool> requestPermission() async {
    try {
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) return await ios.requestPermissions(alert: true, sound: true) ?? false;
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.requestNotificationsPermission() ?? false;
    } catch (e) {
      debugPrint('notification permission failed: $e');
    }
    return false;
  }

  /// 매일 [minutes](자정부터 분)에 아침 알림. null 이면 끈다.
  static Future<void> morning(int? minutes) => _safe(() async {
        await _plugin.cancel(id: _morningId);
        if (minutes == null) return;
        final now = tz.TZDateTime.now(tz.local);
        var at = tz.TZDateTime(tz.local, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
        if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
        await _plugin.zonedSchedule(
          id: _morningId,
          title: '오늘 나가도 돼?',
          body: '오늘 외출 점수를 확인해 보세요',
          scheduledDate: at,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      });

  /// [rainAt] 한 시간 전(이미 지났으면 1분 뒤)에 비 알림. null 이면 예약을 지운다.
  static Future<void> rain(DateTime? rainAt, String place) => _safe(() async {
        await _plugin.cancel(id: _rainId);
        if (rainAt == null) return;
        final now = tz.TZDateTime.now(tz.local);
        var at = tz.TZDateTime.from(rainAt, tz.local).subtract(const Duration(hours: 1));
        if (at.isBefore(now.add(const Duration(minutes: 1)))) at = now.add(const Duration(minutes: 1));
        await _plugin.zonedSchedule(
          id: _rainId,
          title: '비 소식',
          body: '$place ${rainAt.hour}시쯤 비 소식이 있어요. 우산을 챙기세요',
          scheduledDate: at,
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      });

  static Future<void> _safe(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('notification failed: $e');
    }
  }
}
