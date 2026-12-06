import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/data/app_state.dart';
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
}
