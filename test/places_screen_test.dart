import 'package:flutter_test/flutter_test.dart';
import 'package:nagado/app.dart';
import 'package:nagado/data/app_state.dart';
import 'package:nagado/data/places.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final seoul = presetPlaces['서울']!.take(3).toList();

  Future<AppState> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'location_consent': false});
    late AppState s;
    await t.runAsync(() async {
      s = await AppState.load();
      await s.completeOnboarding(picked: seoul, sens: s.sensitivity);
      await s.selectPlace(2);
    });
    await t.pumpWidget(NagadoApp(state: s));
    await t.pump(const Duration(seconds: 2));
    await t.tap(find.text('동네'));
    await t.pump(const Duration(seconds: 2));
    return s;
  }

  Future<void> swipe(WidgetTester t, String name, double dx) async {
    await t.drag(find.text(name).last, Offset(dx, 0));
    await t.pump();
    await t.pump(const Duration(seconds: 1)); // 열리는 애니메이션
  }

  Future<void> settle(WidgetTester t) async {
    for (var k = 0; k < 10; k++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.pump(const Duration(seconds: 3)); // 스낵바·토스트 타이머 정리
  }

  testWidgets('왼쪽으로 밀어 휴지통을 누르면 지우고, 별표한 동네는 그대로', (t) async {
    final s = await open(t);
    await swipe(t, seoul[0].name, -200);
    await t.tap(find.bySemanticsLabel('지우기').first);
    await settle(t);

    expect(t.takeException(), isNull);
    expect(s.places, seoul.sublist(1));
    expect(s.place, seoul[2], reason: '앞쪽을 지워도 별표는 같은 동네');
  });

  testWidgets('오른쪽으로 밀어 집 버튼을 누르면 내 집으로 고정되고 맨 위로', (t) async {
    final s = await open(t);
    await swipe(t, seoul[1].name, 200);
    await t.tap(find.bySemanticsLabel('내 집으로 고정').at(1));
    await settle(t);

    expect(s.home, seoul[1]);
    expect(s.places.first, seoul[1]);
    expect(s.place, seoul[2], reason: '고정해도 첫 화면은 그대로');
    expect(find.textContaining('내 집 ·'), findsOneWidget);
  });

  test('현재 위치를 내 집으로 고정하면 그 동을 따로 저장하고, 현재 위치 칸은 남는다', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppState.load();
    const cur = Place('성내1동', 37.53, 127.12, isCurrent: true, code: '1174065000', area: '서울특별시 강동구');
    await s.completeOnboarding(picked: [cur, ...seoul], sens: s.sensitivity);
    expect(await s.toggleHome(cur), isTrue);
    expect(s.home?.isCurrent, isFalse);
    expect(s.home?.code, cur.code);
    expect(s.places.where((p) => p.code == cur.code), [s.home], reason: '같은 동이면 한 줄만');
    expect(await s.toggleHome(cur), isTrue);
    expect(s.home, isNotNull, reason: '현재 위치 칸에서 다시 눌러도 풀리지 않는다');
    expect(await s.toggleHome(const Place('현재 위치', 37.5, 127.0, isCurrent: true)), isFalse, reason: '동을 못 찾았으면 고정 불가');
  });
}
