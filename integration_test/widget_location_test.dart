// 위치가 바뀔 때 홈 화면 위젯 데이터가 맞게 바뀌는지 끝에서 끝까지 본다(iOS 시뮬레이터).
// 'MOVE:<곳>' 에서 바깥 스크립트가 simctl 로 위치를 옮기고, 'CHECK' 마다 App Group 의 nagado_widget(위젯이 읽는 값)을 확인한다.
// 실행: tool/widget_location_check.sh (위치 권한 미리 허용, 강릉 교2동에서 시작)
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nagado/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('위치 변화와 위젯', (t) async {
    Future<void> idle([int ms = 1200]) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 16));
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
    }

    Future<void> waitFor(Finder f, [int seconds = 40]) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (f.evaluate().isEmpty) {
        if (DateTime.now().isAfter(end)) fail('안 나타남: $f');
        await idle(250);
      }
    }

    Finder on(String s) => find.text(s).hitTestable();

    Future<void> tap(Finder f, [int after = 1500]) async {
      await waitFor(f);
      await t.tap(f.first, warnIfMissed: false);
      await idle(after);
    }

    // ignore: avoid_print
    void say(String s) => print(s);

    /// 위젯 저장값(App Group 의 nagado_widget)이 [place]·[current] 가 될 때까지 기다린다.
    Future<void> check(String n, String place, {required bool current}) async {
      String? got;
      final end = DateTime.now().add(const Duration(seconds: 40));
      while (DateTime.now().isBefore(end)) {
        final raw = await HomeWidget.getWidgetData<String>('nagado_widget');
        if (raw != null) {
          final j = jsonDecode(raw) as Map<String, dynamic>;
          got = '${j['place']} current=${j['current']} date=${j['date']}';
          if (j['place'] == place && j['current'] == current) break;
        }
        await idle(500);
      }
      say('CHECK:$n → $got');
      expect(got, startsWith('$place current=$current'), reason: n);
      await idle(1500);
    }

    Future<void> move(String where) async {
      say('MOVE:$where');
      await idle(3000);
    }

    Future<void> locateHere() async {
      await tap(on('현재 위치'), 3000); // 찾았다는 스낵바는 keepWords 문자 때문에 텍스트로 못 찾는다 → 위젯 값으로 확인
    }

    Future<void> swipe(String row, double dx, String action) async {
      await waitFor(on(row));
      await t.drag(on(row).first, Offset(dx, 0));
      await idle(800);
      await tap(find.bySemanticsLabel(action).hitTestable(), 2500);
    }

    app.main();
    await idle(2500);
    for (var i = 0; i < 3; i++) {
      await tap(on('다음'));
    }
    await tap(on('동의하고 시작'), 3000);
    await tap(on('점수 보러 가기'), 3000);
    await waitFor(on('지금 나가도 돼?'));
    await check('1 강릉 교2동, 현재 위치', '교2동', current: true);

    await tap(on('동네'));
    await tap(on('+ 동네 추가'));
    await tap(on('부산광역시'));
    await tap(on('해운대구'));
    await tap(on('우1동'), 4000);
    await check('2 우1동을 추가해도 맨 앞은 교2동(현재 위치)', '교2동', current: true);

    await move('seoul');
    await locateHere();
    await check('3 서울로 옮김 → 성내2동(현재 위치)', '성내2동', current: true);

    await swipe('성내2동', 200, '내 집으로 고정');
    await check('4 성내2동을 내 집으로 고정해도 위젯은 현재 위치', '성내2동', current: true);

    await move('gangneung');
    await locateHere();
    await check('5 강릉으로 옮김 → 교2동(현재 위치), 내 집은 목록 표시만', '교2동', current: true);
    say('SHOT:places'); // 내 집 아이콘·현재 위치 초록 점·안내 문구 줄바꿈
    await idle(2000);

    await move('seoul');
    await locateHere();
    await check('6 내 집 동으로 돌아옴 → 성내2동(현재 위치), 줄은 하나', '성내2동', current: true);

    await swipe('성내2동', 200, '내 집 고정 풀기');
    await check('7 고정 풀기 → 그대로 성내2동(현재 위치)', '성내2동', current: true);

    await move('gangneung');
    await locateHere();
    await check('8 강릉 → 교2동(현재 위치)', '교2동', current: true);

    await tap(on('설정'));
    // 줄 글자가 아니라 그 줄의 스위치를 눌러야 꺼진다.
    await waitFor(on('현재 위치 사용'));
    final row = find.ancestor(of: on('현재 위치 사용'), matching: find.byType(Row)).first;
    await tap(find.descendant(of: row, matching: find.byType(Switch)), 2500);
    await check('9 위치 동의 철회(내 집 없음) → 목록 맨 앞 성내2동', '성내2동', current: false);

    await tap(on('동네'));
    await swipe('성내2동', -200, '지우기');
    await check('10 맨 앞 지우기 → 우1동', '우1동', current: false);
  });
}
