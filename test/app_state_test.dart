import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/app_state.dart';
import 'package:nagado/data/location.dart';
import 'package:nagado/data/models.dart';
import 'package:nagado/data/places.dart';
import 'package:nagado/data/repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const cur = Place('현재 위치', 37.53, 127.12, isCurrent: true);
  final gangdong = presetPlaces['서울']!.first;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('위치 동의는 처음엔 묻지 않은 상태', () async {
    final s = await AppState.load();
    expect(s.locationConsent, isNull);
    expect(await s.locateAndShow(), isNull, reason: '동의 전에는 위치를 잡지 않는다');
  });

  test('동의 여부와 시각이 저장된다', () async {
    final s = await AppState.load();
    await s.setLocationConsent(true);
    final again = await AppState.load();
    expect(again.locationConsent, isTrue);
    expect(again.locationConsentAt, isNotNull);
  });

  test('철회하면 저장된 현재 위치를 지운다', () async {
    final s = await AppState.load();
    await s.completeOnboarding(picked: [cur, gangdong], sens: s.sensitivity);
    await s.setLocationConsent(true);
    expect(await s.setLocationConsent(false), isTrue);
    expect(s.places, [gangdong]);
    expect(s.locationConsent, isFalse);
  });

  test('온보딩에서 거절하면 동네가 없어도 거절을 기록한다', () async {
    final s = await AppState.load();
    expect(await s.setLocationConsent(false), isTrue);
    expect((await AppState.load()).locationConsent, isFalse, reason: '홈에서 다시 묻지 않게');
  });

  test('현재 위치밖에 없으면 철회를 막는다', () async {
    final s = await AppState.load();
    await s.completeOnboarding(picked: [cur], sens: s.sensitivity);
    await s.setLocationConsent(true);
    expect(await s.setLocationConsent(false), isFalse);
    expect(s.places, [cur]);
    expect(s.locationConsent, isTrue);
  });

  test('현재 위치는 가까운 동네 이름으로 보인다', () {
    expect(displayName(cur), isNot('현재 위치'));
    expect(displayName(gangdong), gangdong.name);
  });

  test('동네를 추가하면 그 동네 날씨를 바로 받아 둔다', () async {
    final s = await AppState.load();
    await s.completeOnboarding(picked: [gangdong], sens: s.sensitivity);
    final mapo = presetPlaces['서울']!.firstWhere((p) => p.name == '마포구');
    expect(await s.addPlace(mapo), isTrue);
    // 예시 데이터는 0.7초 늦게 온다.
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(s.cached(mapo), isNotNull);
  });

  group('앱을 켤 때 현재 위치', () {
    const here = Place('성내2동', 37.53, 127.12, isCurrent: true, code: '1174060000', area: '서울특별시 강동구');
    const old = Place('교2동', 37.76, 128.90, isCurrent: true, code: '5115061500', area: '강원특별자치도 강릉시');

    Future<AppState> opened() async {
      final s = await AppState.load();
      await s.completeOnboarding(picked: [old, gangdong], sens: s.sensitivity);
      await s.setLocationConsent(true);
      return s;
    }

    test('처음에 위치를 제때 못 잡으면 잠시 뒤 한 번 더 찾아 지금 위치 날씨로 바꾼다', () async {
      final s = await opened();
      var calls = 0;
      s.locate = () async => ++calls == 1 ? const LocationFail('x', retryable: true) : const LocationOk(here);
      final r = await s.locateOnLaunch(retryAfter: const Duration(milliseconds: 10));
      expect(r, isA<LocationOk>());
      expect(calls, 2);
      expect(s.place, here);
      expect(s.conditions, isNotNull);
      expect(s.loading, isFalse);
    });

    test('권한 문제처럼 다시 찾아도 안 되는 실패는 다시 찾지 않는다(권한 팝업 반복 방지)', () async {
      final s = await opened();
      var calls = 0;
      s.locate = () async {
        calls++;
        return const LocationFail('권한 없음');
      };
      await s.locateOnLaunch(retryAfter: const Duration(milliseconds: 10));
      expect(calls, 1);
    });

    test('저장된 동네 날씨를 받는 중에 위치가 바뀌어도 지금 위치 날씨가 남는다', () async {
      final s = await opened();
      s.locate = () async => const LocationOk(here);
      final first = s.refresh(); // 저장된 동네(교2동)
      await s.locateOnLaunch(); // 성내2동으로 바뀌고 다시 받는다
      await first;
      expect(s.place, here);
      expect(s.conditions, s.cached(here));
      expect(s.loading, isFalse);
    });
  });

  group('홈 화면 위젯은 늘 지금 위치, 모르면 내 집', () {
    // home_widget 채널로 저장되는 JSON 을 가로챈다.
    final saved = <Map<String, dynamic>>[];
    String? widgetPlace() => saved.isEmpty ? null : saved.last['place'] as String?;
    bool? widgetCurrent() => saved.isEmpty ? null : saved.last['current'] as bool?;
    final mapo = presetPlaces['서울']!.firstWhere((p) => p.name == '마포구');
    const here = Place('성내2동', 37.53, 127.12, isCurrent: true, code: '1174060000', area: '서울특별시 강동구');

    setUp(() {
      saved.clear();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (c) async {
        if (c.method == 'saveWidgetData') saved.add(jsonDecode((c.arguments as Map)['data'] as String) as Map<String, dynamic>);
        return true;
      });
    });
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    // 예시 데이터는 0.7초 늦게 온다. 다른 동네 받기까지 기다린다.
    Future<void> settle() => Future<void>.delayed(const Duration(seconds: 3));

    Future<AppState> start(List<Place> picked) async {
      final s = await AppState.load();
      await s.completeOnboarding(picked: picked, sens: s.sensitivity);
      await s.setLocationConsent(true);
      await settle();
      return s;
    }

    test('처음엔 현재 위치', () async {
      await start([here, gangdong, mapo]);
      expect(widgetPlace(), '성내2동');
      expect(widgetCurrent(), isTrue);
    });

    test('다른 동네를 내 집으로 고정해도 위젯은 현재 위치', () async {
      final s = await start([here, gangdong, mapo]);
      await s.toggleHome(mapo);
      await settle();
      expect(s.places.first, mapo, reason: '목록에선 내 집이 맨 위');
      expect(widgetPlace(), '성내2동');
      expect(widgetCurrent(), isTrue);
    });

    test('현재 위치를 내 집으로 고정해도(줄이 합쳐져도) 위젯은 현재 위치 표시', () async {
      final s = await start([here, gangdong]);
      await s.toggleHome(here);
      await settle();
      expect(s.places.where((p) => p.isCurrent), isEmpty);
      expect(widgetPlace(), '성내2동');
      expect(widgetCurrent(), isTrue);
    });

    test('위치 동의를 철회하면 현재 위치가 사라지고 내 집', () async {
      final s = await start([here, gangdong, mapo]);
      await s.toggleHome(mapo);
      await s.setLocationConsent(false);
      await settle();
      expect(widgetPlace(), '마포구');
      expect(widgetCurrent(), isFalse);
    });

    test('철회했는데 내 집도 없으면 목록 맨 앞', () async {
      final s = await start([here, gangdong, mapo]);
      await s.selectPlace(2);
      await settle();
      await s.setLocationConsent(false);
      await settle();
      expect(widgetPlace(), gangdong.name);
      expect(widgetCurrent(), isFalse);
    });

    test('위치를 모르면 앱을 열 때도 내 집부터', () async {
      final s = await start([gangdong, mapo]);
      await s.toggleHome(mapo);
      await settle();
      expect(widgetPlace(), '마포구');
      final again = await AppState.load();
      expect(again.place, mapo);
    });

    test('현재 위치 줄을 지우면 내 집', () async {
      final s = await start([here, gangdong, mapo]);
      await s.toggleHome(mapo);
      await s.removePlace(s.places.indexOf(here));
      await settle();
      expect(widgetPlace(), '마포구');
    });

    test('민감 항목을 바꾸면 위젯 점수도 다시 계산', () async {
      final s = await start([gangdong]);
      final before = saved.length;
      await s.setSensitivity(const Sensitivity(dust: true, heat: true, cold: true, pollen: true));
      await settle();
      expect(saved.length, greaterThan(before));
    });
  });
}
