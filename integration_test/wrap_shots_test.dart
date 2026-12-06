// 줄바꿈 점검용: 화면마다 'SHOT:<이름>' 을 찍고 멈춘다. 바깥 스크립트가 그때 simctl 로 캡처한다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nagado/main.dart' as app;
import 'package:nagado/ui/widgets.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('줄바꿈 캡처', (t) async {
    Future<void> idle([int ms = 1200]) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 16));
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
    }

    Future<void> waitFor(Finder f) async {
      final end = DateTime.now().add(const Duration(seconds: 30));
      while (f.evaluate().isEmpty) {
        if (DateTime.now().isAfter(end)) fail('안 나타남: $f');
        await idle(250);
      }
    }

    Future<void> tap(Finder f, [int after = 1500]) async {
      await waitFor(f);
      await t.tap(f.first, warnIfMissed: false);
      await idle(after);
    }

    Future<void> shot(String name) async {
      await idle(1800); // 등장 애니메이션이 끝나게
      // ignore: avoid_print
      print('SHOT:$name');
      await idle(1500); // 캡처할 동안 멈춤
    }

    Future<void> scroll(Finder on, double dy) async {
      await t.timedDrag(on.first, Offset(0, dy), const Duration(milliseconds: 500), warnIfMissed: false);
      await idle(900);
    }

    Finder on(String s) => find.text(s).hitTestable();

    app.main();
    await idle(2500);
    await shot('01_intro');
    await tap(on('다음'));
    await shot('02_score');
    await tap(on('다음'));
    await shot('03_best');
    await tap(on('다음'));
    await shot('04_consent');
    await tap(on('동의 안 하고 직접 고를게요'));
    await shot('05_setup');
    await tap(on('+ 다른 동네'));
    await shot('06_picker_sido');
    await tap(on('전북특별자치도'));
    await shot('07_picker_sgg');
    await tap(on('전주시완산구'));
    await shot('08_picker_dong');
    await t.tapAt(const Offset(20, 80));
    await idle(900);
    await tap(on('강동구'));
    await tap(on('시작하기'), 4000);
    await waitFor(on('지금 나가도 돼?'));
    await shot('10_home_top');
    await scroll(on('지금 나가도 돼?'), -500);
    await shot('11_home_mid');
    await scroll(find.byType(HourlyChart).hitTestable(), -700);
    await shot('12_home_bottom');
    await scroll(on('지금 상태'), 1400);
    await tap(on('/ 100'));
    await shot('13_breakdown');
    for (var i = 0; i < 6; i++) {
      await tap(find.byTooltip('다음 시간').hitTestable(), 500);
    }
    await shot('14_breakdown_later');
    await tap(on('닫기'), 900);
    await tap(find.byIcon(Icons.keyboard_arrow_down_rounded).hitTestable());
    await shot('15_switch_sheet');
    await t.tapAt(const Offset(20, 80));
    await idle(900);
    await tap(on('동네'));
    await shot('20_places');
    await tap(on('설정'));
    await shot('30_settings_top');
    await scroll(on('위치'), -600);
    await shot('31_settings_bottom');
    await tap(on('점수 계산 방법'), 2000);
    await shot('32_formula');
    await t.tapAt(const Offset(20, 80));
    await idle(900);
    await tap(on('데이터 출처'), 2000);
    await shot('33_sources');
    await t.tapAt(const Offset(20, 80));
    await idle(900);
    if (on('예시 날씨 바꾸기').evaluate().isNotEmpty) {
      await tap(on('예시 날씨 바꾸기'));
      await shot('34_scenario');
      await t.tapAt(const Offset(20, 80));
      await idle(900);
    }
    await scroll(on('정보'), 600);
    await tap(find.byType(Switch).hitTestable().at(4), 300); // 위치 사용 → 동의 팝업
    await shot('35_location_popup');
  });
}
